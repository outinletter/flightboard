import XCTest
@testable import KERadar

final class TimetableTests: XCTestCase {
    private func timetable(_ entries: [String]) throws -> Timetable {
        let json = #"{"airlines":{"KE":["KOREAN AIR","대한항공"]},"airports":{"ICN":["SEOUL INCHEON","인천"],"LHR":["LONDON","런던"],"NRT":["TOKYO NARITA","도쿄 나리타"]},"sources":[{"airline":"KE","collectedAt":"2026-10-28","url":"https://example.com","note":"test"}],"flights":["#
            + entries.joined(separator: ",") + "]}"
        return try JSONDecoder().decode(Timetable.self, from: Data(json.utf8))
    }
    // 2026-11-30 is a Monday.
    private let monday = #"{"a":"KE","n":"703","o":"ICN","d":"NRT","dep":"09:00","depOff":540,"arr":"11:20","arrOff":540,"arrDay":0,"days":"1","eq":"77W","from":"2026-11-01","to":"2026-12-31"}"#
    private let daily = #"{"a":"KE","n":"701","o":"ICN","d":"NRT","dep":"07:30","depOff":540,"arr":"09:50","arrOff":540,"arrDay":0,"days":"1234567","eq":null,"from":"2026-11-01","to":"2026-11-30"}"#
    private let overnight = #"{"a":"KE","n":"908","o":"LHR","d":"ICN","dep":"18:50","depOff":0,"arr":"16:25","arrOff":540,"arrDay":1,"days":"1","eq":"77W","from":"2026-10-25","to":"2027-01-31"}"#

    func testBundledTimetableDecodesWithNames() {
        let t = Timetable.bundled
        XCTAssertFalse(t.flights.isEmpty)
        for f in t.flights { XCTAssertNotNil(t.airports[f.o]); XCTAssertNotNil(t.airports[f.d]); XCTAssertNotNil(t.airlines[f.a]) }
    }
    func testIsoWeekday() {
        XCTAssertEqual(Timetable.isoWeekday("2026-11-30"), 1)
        XCTAssertEqual(Timetable.isoWeekday("2026-11-29"), 7)
    }
    func testDeparturesRespectDaysAndValidityAndSortByTime() throws {
        let t = try timetable([monday, daily])
        XCTAssertEqual(t.board(airport: "ICN", direction: .departures, date: "2026-11-30").map(\.flightNumber), ["KE701", "KE703"])
        XCTAssertEqual(t.board(airport: "ICN", direction: .departures, date: "2026-11-29").map(\.flightNumber), ["KE701"]) // Sunday
        XCTAssertEqual(t.board(airport: "ICN", direction: .departures, date: "2026-12-07").map(\.flightNumber), ["KE703"]) // daily expired
    }
    func testArrivalNextDayUsesDepartureWeekday() throws {
        let t = try timetable([overnight])
        let rows = t.board(airport: "ICN", direction: .arrivals, date: "2026-12-01") // departs Monday 11-30
        XCTAssertEqual(rows.map(\.time), ["16:25"]); XCTAssertEqual(rows.first?.dayShift, 1); XCTAssertEqual(rows.first?.otherAirport, "LHR")
        XCTAssertTrue(t.board(airport: "ICN", direction: .arrivals, date: "2026-11-30").isEmpty)
    }
    func testScheduledInstantUsesAirportOffset() throws {
        let t = try timetable([overnight])
        let row = try XCTUnwrap(t.board(airport: "LHR", direction: .departures, date: "2026-11-30").first)
        XCTAssertEqual(row.scheduled, Timetable.utcMidnight("2026-11-30")!.addingTimeInterval(18 * 3600 + 50 * 60))
        XCTAssertEqual(t.utcOffset(of: "LHR", on: "2026-11-30"), 0)
    }
    func testLocalDateAtAirport() throws {
        let t = try timetable([monday])
        let instant = Timetable.utcMidnight("2026-11-29")!.addingTimeInterval(20 * 3600) // 20:00 UTC = 05:00 next day in Seoul
        XCTAssertEqual(t.localDate(at: "ICN", now: instant), "2026-11-30")
    }
    func testAirlineNamesAndKoreanAirports() throws {
        let t = try timetable([monday])
        XCTAssertEqual(t.airlineName("KE"), "대한항공")
        XCTAssertEqual(t.airlineName("ZZ"), "ZZ")
        for code in Timetable.bundled.airportCodes where Timetable.koreanAirports.contains(code) { XCTAssertNotNil(Timetable.bundled.airports[code]) }
        XCTAssertTrue(Timetable.koreanAirports.isSuperset(of: ["ICN", "GMP", "CJU", "PUS"]))
    }
    func testFlightNumberLookupIgnoresDateAndLeadingZeros() throws {
        let t = try timetable([monday, daily, overnight])
        XCTAssertEqual(t.flightNumbers(matching: "703"), ["KE703"])
        XCTAssertEqual(t.flightNumbers(matching: "ke 70"), ["KE701", "KE703"])
        XCTAssertEqual(t.flightNumbers(matching: "KE0908"), ["KE908"])
        XCTAssertTrue(t.flightNumbers(matching: "LONDON").isEmpty)
        XCTAssertEqual(t.entries(of: "KE908").first?.d, "ICN")
    }
    func testDurationAndNextDeparture() throws {
        let t = try timetable([monday, overnight])
        let lhr = try XCTUnwrap(t.entries(of: "KE908").first), nrt = try XCTUnwrap(t.entries(of: "KE703").first)
        XCTAssertEqual(Timetable.durationMinutes(nrt), 140)
        XCTAssertEqual(Timetable.durationMinutes(lhr), 755) // 18:50Z -> 07:25Z next day
        XCTAssertEqual(Timetable.nextDeparture(nrt, onOrAfter: "2026-11-28"), "2026-11-30")
        XCTAssertNil(Timetable.nextDeparture(nrt, onOrAfter: "2027-01-05"))
    }
    func testDetailExtras() throws {
        let back = #"{"a":"KE","n":"704","o":"NRT","d":"ICN","dep":"13:30","depOff":540,"arr":"16:00","arrOff":540,"arrDay":0,"days":"1","eq":"77W","from":"2026-11-01","to":"2026-12-31"}"#
        let other = #"{"a":"OZ","n":"102","o":"ICN","d":"NRT","dep":"08:00","depOff":540,"arr":"10:20","arrOff":540,"arrDay":0,"days":"135","eq":null,"from":"2026-11-01","to":"2026-12-31"}"#
        let t = try timetable([monday, daily, overnight, back, other])
        XCTAssertEqual(Timetable.aircraftName("781"), "보잉 787-10")
        XCTAssertNil(Timetable.aircraftName(nil))
        XCTAssertEqual(Timetable.aircraftShort("77W"), "B777-300ER")
        XCTAssertEqual(Timetable.aircraftShort("32Q"), "A321neo")
        XCTAssertEqual(Timetable.durationText(140), "2시간20분")
        XCTAssertEqual(Timetable.durationText(55), "55분")
        XCTAssertEqual(t.board(airport: "ICN", direction: .departures, date: "2026-11-30").first?.duration, 140)
        XCTAssertEqual(Timetable.weeklySummary("1234567"), "매일 (주 7회)")
        XCTAssertEqual(Timetable.weeklySummary("135"), "주 3회 · 월·수·금")
        XCTAssertEqual(Timetable.timeDifference(try XCTUnwrap(t.entries(of: "KE908").first)), "도착지가 9시간 빠름")
        XCTAssertEqual(Timetable.timeDifference(try XCTUnwrap(t.entries(of: "KE703").first)), "시차 없음")
        XCTAssertEqual(t.returnFlights(of: "KE703"), ["KE704"])
        XCTAssertEqual(t.sameRouteFlights(of: "KE703", on: "2026-12-05").map(\.flightNumber), ["OZ102"]) // KE701 ended 11-30
        XCTAssertEqual(t.sameRouteFlights(of: "KE703", on: "2026-11-28").map(\.flightNumber), ["KE701", "OZ102"])
    }
    func testRegionFilter() throws {
        let json = #"{"airlines":{"KE":["KOREAN AIR","대한항공"]},"airports":{"ICN":["SEOUL INCHEON","인천"],"LHR":["LONDON","런던"],"NRT":["TOKYO NARITA","도쿄 나리타"]},"regions":[{"id":"KR","name":"대한민국","airports":["ICN"]},{"id":"NEA","name":"동북아시아","airports":["NRT"]},{"id":"EU","name":"유럽","airports":["LHR"]},{"id":"ME","name":"중동/아프리카","airports":[]}],"sources":[],"flights":["#
            + [monday, overnight].joined(separator: ",") + "]}"
        let t = try JSONDecoder().decode(Timetable.self, from: Data(json.utf8))
        XCTAssertEqual(t.activeRegions.map(\.id), ["NEA", "EU"]) // no domestic flight -> 대한민국 hidden, empty region hidden
        XCTAssertFalse(t.flight("KE908", touches: try XCTUnwrap(t.region("KR")))) // international flights belong to the foreign region
        let eu = try XCTUnwrap(t.region("EU"))
        XCTAssertTrue(t.flight("KE908", touches: eu))
        XCTAssertFalse(t.flight("KE703", touches: eu))
        XCTAssertEqual(t.flightCount(in: eu), 1)
        XCTAssertNil(t.region(nil))
        XCTAssertNil(try timetable([monday]).regions) // older data without regions still decodes
        for code in Timetable.bundled.airportCodes { XCTAssertTrue(Timetable.bundled.regions!.contains { $0.airports.contains(code) }, code) }
    }
    func testSchedulePeriods() throws {
        let winter = #"{"a":"KE","n":"781","o":"ICN","d":"FUK","dep":"18:40","depOff":540,"arr":"20:05","arrOff":540,"arrDay":0,"days":"1234567","eq":"32Q","from":"2026-10-25","to":"2026-12-16"}"#
        let summer = #"{"a":"KE","n":"781","o":"ICN","d":"FUK","dep":"18:35","depOff":540,"arr":"20:00","arrOff":540,"arrDay":0,"days":"1234567","eq":"7M8","from":"2027-03-28","to":"2027-10-30"}"#
        let t = try timetable([winter, summer])
        let e = t.entries(of: "KE781")
        XCTAssertEqual(e.map(Timetable.seasonLabel), ["2026 동계", "2027 하계"])
        XCTAssertEqual(Timetable.seasonLabel(try timetable([daily]).entries(of: "KE701")[0]), "2026 동계")
        XCTAssertEqual(Timetable.status(e[0], today: "2026-11-29"), .current)
        XCTAssertEqual(Timetable.status(e[1], today: "2026-11-29"), .upcoming)
        XCTAssertEqual(Timetable.status(e[0], today: "2027-01-05"), .ended)
        let gaps = Timetable.scheduleGaps(e, today: "2026-11-29")
        XCTAssertEqual(gaps.map(\.from), ["2026-12-17"]); XCTAssertEqual(gaps.map(\.to), ["2027-03-27"])
        XCTAssertTrue(Timetable.scheduleGaps(e, today: "2027-04-01").isEmpty) // gap already in the past
    }
    func testOneSidedIncheonEntries() throws {
        let depOnly = #"{"a":"OZ","n":"132","o":"ICN","d":"FUK","dep":"06:10","depOff":540,"arr":null,"arrOff":null,"arrDay":0,"days":"1234567","eq":null,"from":"2026-10-25","to":"2027-03-27"}"#
        let arrOnly = #"{"a":"VN","n":"440","o":"CXR","d":"ICN","dep":null,"depOff":null,"arr":"04:25","arrOff":540,"arrDay":0,"days":"1","eq":null,"from":"2026-10-25","to":"2027-03-27"}"#
        let t = try timetable([depOnly, arrOnly])
        XCTAssertEqual(t.board(airport: "ICN", direction: .departures, date: "2026-11-30").map(\.flightNumber), ["OZ132"])
        XCTAssertEqual(t.board(airport: "ICN", direction: .arrivals, date: "2026-11-30").map(\.flightNumber), ["VN440"]) // Monday, by arrival date
        XCTAssertTrue(t.board(airport: "ICN", direction: .arrivals, date: "2026-12-01").isEmpty)
        XCTAssertTrue(t.board(airport: "FUK", direction: .arrivals, date: "2026-11-30").isEmpty)    // other side unknown: not shown
        XCTAssertTrue(t.board(airport: "CXR", direction: .departures, date: "2026-11-30").isEmpty)
        let oz = try XCTUnwrap(t.entries(of: "OZ132").first), vn = try XCTUnwrap(t.entries(of: "VN440").first)
        XCTAssertNil(Timetable.durationMinutes(oz)); XCTAssertEqual(Timetable.timeDifference(oz), "알 수 없음")
        XCTAssertEqual(oz.homeAirport, "ICN"); XCTAssertEqual(vn.homeAirport, "ICN"); XCTAssertEqual(vn.knownTime, "04:25")
        XCTAssertEqual(t.utcOffset(of: "ICN", on: "2026-11-30"), 540); XCTAssertNil(t.utcOffset(of: "FUK", on: "2026-11-30"))
    }
    func testAirportsBusiestFirst() throws {
        XCTAssertEqual(try timetable([monday, daily, overnight]).airportCodes.first, "ICN")
    }
}
