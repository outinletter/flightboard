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
    func testAirportsBusiestFirst() throws {
        XCTAssertEqual(try timetable([monday, daily, overnight]).airportCodes.first, "ICN")
    }
}
