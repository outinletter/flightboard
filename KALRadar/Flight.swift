import Foundation

/// Published airline timetable bundled with the app (generated from Shared/radar.json). Not real-time.
struct Timetable: Decodable, Sendable {
    struct Source: Decodable, Sendable { let airline: String; let collectedAt: String; let url: String; let note: String }
    struct Entry: Decodable, Sendable, Hashable {
        let a: String, n: String, o: String, d: String
        /// Either side may be missing (Incheon-only data publishes only the Incheon time); never guessed.
        let dep: String?, depOff: Int?, arr: String?, arrOff: Int?, arrDay: Int
        let days: String, eq: String?, from: String, to: String
        var flightNumber: String { a + n }
        /// The published time used for ordering: departure if known, else arrival.
        var knownTime: String { dep ?? arr ?? "" }
        /// Airport whose local date the days/validity refer to (origin unless only the arrival is published).
        var homeAirport: String { dep != nil ? o : d }
    }
    struct Region: Decodable, Sendable, Hashable, Identifiable { let id: String; let name: String; let airports: [String] }
    let airlines: [String: [String]]
    let airports: [String: [String]]
    let regions: [Region]?
    let sources: [Source]
    let flights: [Entry]

    static let bundled: Timetable = {
        do { return try JSONDecoder().decode(Timetable.self, from: Data(SharedRadar.timetableJSON.utf8)) }
        catch { fatalError("Bundled timetable is invalid: \(error)") }
    }()

    enum Direction: String, CaseIterable, Identifiable, Sendable {
        case departures, arrivals
        var id: String { rawValue }
        var title: String { self == .departures ? "DEPARTURES" : "ARRIVALS" }
        var korean: String { self == .departures ? "출발" : "도착" }
    }

    struct Row: Identifiable, Hashable, Sendable {
        let id: String
        let time: String          // local time at the board airport, HH:mm
        let flightNumber: String  // e.g. KE033
        let airline: String
        let otherAirport: String  // destination (departures) or origin (arrivals)
        let aircraft: String?
        let scheduled: Date       // UTC instant of the scheduled time
        let duration: Int?        // scheduled block time in minutes
        let dayShift: Int         // arrivals: days after the departure date
    }

    /// Airports that appear in the timetable, busiest first.
    var airportCodes: [String] {
        var counts: [String: Int] = [:]
        for f in flights { counts[f.o, default: 0] += 1; counts[f.d, default: 0] += 1 }
        return counts.keys.sorted { (counts[$0]!, $1) > (counts[$1]!, $0) }
    }
    /// Airports in Korea (shown first in the airport picker).
    static let koreanAirports: Set<String> = ["ICN", "GMP", "PUS", "CJU", "TAE", "CJJ", "MWX", "KWJ", "YNY", "RSU", "USN", "KPO", "WJU", "HIN", "KUV"]
    func airlineName(_ code: String) -> String { airlines[code]?.last ?? code }
    func city(_ code: String) -> String { airports[code]?.first ?? code }
    func koreanCity(_ code: String) -> String { airports[code]?.last ?? code }

    /// UTC offset (minutes) of an airport, taken from entries whose validity covers the date.
    func utcOffset(of airport: String, on date: String) -> Int? {
        let covering = flights.filter { $0.from <= date && date <= $0.to }
        if let off = covering.first(where: { $0.o == airport && $0.depOff != nil })?.depOff { return off }
        if let off = covering.first(where: { $0.d == airport && $0.arrOff != nil })?.arrOff { return off }
        return flights.first(where: { $0.o == airport && $0.depOff != nil })?.depOff ?? flights.first(where: { $0.d == airport && $0.arrOff != nil })?.arrOff
    }
    /// Calendar date (yyyy-MM-dd) at the airport for an instant.
    func localDate(at airport: String, now: Date) -> String {
        let deviceGuess = Self.dateString(now.addingTimeInterval(TimeInterval(TimeZone.current.secondsFromGMT(for: now))))
        let offset = utcOffset(of: airport, on: deviceGuess) ?? TimeZone.current.secondsFromGMT(for: now) / 60
        return Self.dateString(now.addingTimeInterval(TimeInterval(offset * 60)))
    }
    /// Range of dates covered by any entry for the airport.
    func coverage(of airport: String) -> ClosedRange<String>? {
        let entries = flights.filter { $0.o == airport || $0.d == airport }
        guard let lower = entries.map(\.from).min(), let upper = entries.map(\.to).max() else { return nil }
        return lower...upper
    }

    func board(airport: String, direction: Direction, date: String) -> [Row] {
        var seen = Set<String>()
        let rows: [Row] = flights.compactMap { f in
            switch direction {
            case .departures:
                guard f.o == airport, let dep = f.dep, let off = f.depOff, operates(f, on: date) else { return nil }
                return row(f, date: date, time: dep, offset: off, other: f.d, shift: 0)
            case .arrivals:
                guard f.d == airport, let arr = f.arr, let off = f.arrOff,
                      let departureDate = Self.shift(date, by: -f.arrDay), operates(f, on: departureDate) else { return nil }
                return row(f, date: date, time: arr, offset: off, other: f.o, shift: f.arrDay)
            }
        }.filter { seen.insert($0.id).inserted }
        return rows.sorted { ($0.time, $0.flightNumber) < ($1.time, $1.flightNumber) }
    }

    private func operates(_ f: Entry, on date: String) -> Bool {
        guard f.from <= date, date <= f.to, let weekday = Self.isoWeekday(date) else { return false }
        return f.days.contains(String(weekday))
    }
    private func row(_ f: Entry, date: String, time: String, offset: Int, other: String, shift: Int) -> Row? {
        guard let midnight = Self.utcMidnight(date) else { return nil }
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return nil }
        let scheduled = midnight.addingTimeInterval(TimeInterval((parts[0] * 60 + parts[1] - offset) * 60))
        return Row(id: "\(f.flightNumber)|\(f.o)|\(f.d)|\(time)", time: time, flightNumber: f.flightNumber, airline: f.a,
                   otherAirport: other, aircraft: f.eq, scheduled: scheduled, duration: Self.durationMinutes(f), dayShift: shift)
    }

    // MARK: Flight-number lookup (independent of the board date)
    /// "KE012" -> "KE12", "0703" -> "703": compares numbers without leading zeros.
    static func canonicalFlight(_ text: String) -> String {
        let t = text.uppercased().filter { !$0.isWhitespace }
        if t.allSatisfy(\.isNumber) { return String(t.drop { $0 == "0" }) }
        guard t.count > 2 else { return t }
        let prefix = t.prefix(2), number = t.dropFirst(2)
        return number.allSatisfy(\.isNumber) ? prefix + String(number.drop { $0 == "0" }) : t
    }
    /// Flight numbers whose number contains the query (exact match first, then prefix, then by airline and number).
    func flightNumbers(matching query: String) -> [String] {
        let q = Self.canonicalFlight(query)
        guard !q.isEmpty, q.contains(where: \.isNumber) else { return [] }
        func rank(_ fn: String) -> Int {
            let c = Self.canonicalFlight(fn)
            return c == q || c.dropFirst(2) == q ? 0 : (c.hasPrefix(q) || c.dropFirst(2).hasPrefix(q) ? 1 : 2)
        }
        return Set(flights.map(\.flightNumber)).filter { Self.canonicalFlight($0).contains(q) }
            .sorted { (rank($0), $0.prefix(2), Int($0.dropFirst(2)) ?? 0) < (rank($1), $1.prefix(2), Int($1.dropFirst(2)) ?? 0) }
    }
    /// Every published entry (route, season) for one flight number.
    func entries(of flightNumber: String) -> [Entry] {
        flights.filter { $0.flightNumber == flightNumber }.sorted { ($0.from, $0.knownTime, $0.o) < ($1.from, $1.knownTime, $1.o) }
    }
    /// Scheduled block time in minutes, from local times and UTC offsets.
    static func durationMinutes(_ e: Entry) -> Int? {
        func minutes(_ t: String) -> Int? { let p = t.split(separator: ":").compactMap { Int($0) }; return p.count == 2 ? p[0] * 60 + p[1] : nil }
        guard let dep = e.dep, let arr = e.arr, let depOff = e.depOff, let arrOff = e.arrOff,
              let d = minutes(dep), let a = minutes(arr) else { return nil }
        let value = (a - arrOff + e.arrDay * 1440) - (d - depOff)
        return value > 0 ? value : nil
    }
    /// First departure date on or after `date` (origin-local) that the entry operates, within its validity.
    static func nextDeparture(_ e: Entry, onOrAfter date: String) -> String? {
        var day = max(date, e.from)
        for _ in 0..<370 {
            guard day <= e.to, let weekday = isoWeekday(day) else { return nil }
            if e.days.contains(String(weekday)) { return day }
            guard let next = shift(day, by: 1) else { return nil }
            day = next
        }
        return nil
    }

    // MARK: Schedule periods (flight detail)
    /// IATA season of an entry by its start date: late March–October is summer (하계), the rest winter (동계).
    static func seasonLabel(_ e: Entry) -> String {
        let p = e.from.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return "" }
        if (3...9).contains(p[1]) { return "\(p[0]) 하계" }
        return "\(p[1] <= 2 ? p[0] - 1 : p[0]) 동계"
    }
    enum PeriodStatus { case current, upcoming, ended }
    static func status(_ e: Entry, today: String) -> PeriodStatus {
        e.to < today ? .ended : (e.from > today ? .upcoming : .current)
    }
    /// Date ranges (from today on) between published periods that have no timetable collected.
    static func scheduleGaps(_ entries: [Entry], today: String) -> [(from: String, to: String)] {
        let sorted = entries.sorted { $0.from < $1.from }
        guard var covered = sorted.first?.to else { return [] }
        var gaps: [(from: String, to: String)] = []
        for e in sorted.dropFirst() {
            if let start = shift(covered, by: 1), e.from > start, covered >= today, let end = shift(e.from, by: -1) {
                gaps.append((from: start, to: end))
            }
            covered = max(covered, e.to)
        }
        return gaps
    }

    // MARK: Regions (filter for the board and flight lookup)
    static let homeRegion = "KR"
    /// Korean carriers, listed first in the airline filter.
    static let koreanAirlines: Set<String> = ["KE", "OZ", "7C", "LJ", "TW", "BX", "ZE", "RS", "WE", "XU", "RF", "YP"]
    /// Regions that have at least one flight, in the published order.
    var activeRegions: [Region] { (regions ?? []).filter { flightCount(in: $0) > 0 } }
    func region(_ id: String?) -> Region? { id.flatMap { id in regions?.first { $0.id == id } } }
    /// Region of an entry: the region of its airport outside Korea; domestic flights belong to Korea.
    func regionIDs(of e: Entry) -> Set<String> {
        let list = regions ?? []
        let ids = [e.o, e.d].compactMap { code in list.first { $0.airports.contains(code) }?.id }
        let foreign = Set(ids.filter { $0 != Self.homeRegion })
        return foreign.isEmpty ? Set(ids) : foreign
    }
    func flight(_ flightNumber: String, touches region: Region) -> Bool {
        entries(of: flightNumber).contains { regionIDs(of: $0).contains(region.id) }
    }
    /// Number of distinct flight numbers in each region.
    func flightCount(in region: Region) -> Int {
        Set(flights.filter { regionIDs(of: $0).contains(region.id) }.map(\.flightNumber)).count
    }

    // MARK: Flight detail extras (all derived from the bundled timetable; no network)
    /// IATA aircraft type codes used in the timetable -> readable names.
    static let aircraftNames: [String: String] = [
        "223": "에어버스 A220-300", "32Q": "에어버스 A321neo", "333": "에어버스 A330-300", "359": "에어버스 A350-900",
        "388": "에어버스 A380-800", "739": "보잉 737-900", "73J": "보잉 737-900ER", "73H": "보잉 737-800",
        "7M8": "보잉 737 MAX 8", "74H": "보잉 747-8i", "773": "보잉 777-300", "77W": "보잉 777-300ER",
        "789": "보잉 787-9", "781": "보잉 787-10",
    ]
    static func aircraftName(_ code: String?) -> String? { code.flatMap { aircraftNames[$0] } }
    /// Short form for board rows: "보잉 777-300ER" -> "B777-300ER", "에어버스 A321neo" -> "A321neo".
    static func aircraftShort(_ code: String?) -> String? {
        aircraftName(code).map { $0.replacingOccurrences(of: "에어버스 ", with: "").replacingOccurrences(of: "보잉 ", with: "B") }
    }
    /// "2시간30분", "55분".
    static func durationText(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)시간" + (minutes % 60 > 0 ? "\(minutes % 60)분" : "") : "\(minutes)분"
    }
    /// "매일 (주 7회)" or "주 3회 · 월·수·금".
    static func weeklySummary(_ days: String) -> String {
        let names = ["월", "화", "수", "목", "금", "토", "일"]
        let on = (1...7).filter { days.contains(String($0)) }
        return on.count == 7 ? "매일 (주 7회)" : "주 \(on.count)회 · " + on.map { names[$0 - 1] }.joined(separator: "·")
    }
    /// Destination clock relative to origin, e.g. "도착지가 9시간 느림", "시차 없음".
    static func timeDifference(_ e: Entry) -> String {
        guard let arrOff = e.arrOff, let depOff = e.depOff else { return "알 수 없음" }
        let diff = arrOff - depOff
        guard diff != 0 else { return "시차 없음" }
        let h = abs(diff) / 60, m = abs(diff) % 60
        return "도착지가 \(h)시간" + (m > 0 ? " \(m)분" : "") + (diff > 0 ? " 빠름" : " 느림")
    }
    /// Same-airline flights on the reverse route, closest flight number first (KE907 -> KE908).
    func returnFlights(of flightNumber: String) -> [String] {
        let mine = entries(of: flightNumber)
        guard let first = mine.first, let number = Int(first.n) else { return [] }
        let routes = Set(mine.map { $0.d + "-" + $0.o })
        let candidates = Set(flights.filter { $0.a == first.a && routes.contains($0.o + "-" + $0.d) }.map(\.flightNumber))
        return candidates.sorted { (abs((Int($0.dropFirst(2)) ?? 0) - number), $0) < (abs((Int($1.dropFirst(2)) ?? 0) - number), $1) }.prefix(3).map { $0 }
    }
    /// Other flights (any airline) on the same origin-destination still valid on `date`, by departure time.
    func sameRouteFlights(of flightNumber: String, on date: String) -> [Entry] {
        let routes = Set(entries(of: flightNumber).map { $0.o + "-" + $0.d })
        var seen = Set<String>()
        return flights.filter { routes.contains($0.o + "-" + $0.d) && $0.flightNumber != flightNumber && $0.to >= date }
            .sorted { ($0.knownTime, $0.flightNumber) < ($1.knownTime, $1.flightNumber) }
            .filter { seen.insert($0.flightNumber).inserted }
    }

    // MARK: Date helpers (all dates are yyyy-MM-dd strings in airport-local terms)
    private static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    static func utcMidnight(_ date: String) -> Date? {
        let p = date.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
    }
    static func dateString(_ instant: Date) -> String {
        let c = utc.dateComponents([.year, .month, .day], from: instant)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }
    static func shift(_ date: String, by days: Int) -> String? {
        utcMidnight(date).map { dateString($0.addingTimeInterval(TimeInterval(days * 86_400))) }
    }
    /// 1 = Monday … 7 = Sunday.
    static func isoWeekday(_ date: String) -> Int? {
        utcMidnight(date).map { (utc.component(.weekday, from: $0) + 5) % 7 + 1 }
    }
}

extension String {
    var nonEmpty: String? { let result = trimmingCharacters(in: .whitespacesAndNewlines); return result.isEmpty ? nil : result }
}
