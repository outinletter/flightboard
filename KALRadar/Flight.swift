import Foundation

/// Published airline timetable bundled with the app (generated from Shared/radar.json). Not real-time.
struct Timetable: Decodable, Sendable {
    struct Source: Decodable, Sendable { let airline: String; let collectedAt: String; let url: String; let note: String }
    struct Entry: Decodable, Sendable, Hashable {
        let a: String, n: String, o: String, d: String
        let dep: String, depOff: Int, arr: String, arrOff: Int, arrDay: Int
        let days: String, eq: String?, from: String, to: String
        var flightNumber: String { a + n }
    }
    let airlines: [String: [String]]
    let airports: [String: [String]]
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
        if let f = covering.first(where: { $0.o == airport }) { return f.depOff }
        if let f = covering.first(where: { $0.d == airport }) { return f.arrOff }
        return flights.first(where: { $0.o == airport }).map(\.depOff) ?? flights.first(where: { $0.d == airport }).map(\.arrOff)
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
                guard f.o == airport, operates(f, on: date) else { return nil }
                return row(f, date: date, time: f.dep, offset: f.depOff, other: f.d, shift: 0)
            case .arrivals:
                guard f.d == airport, let departureDate = Self.shift(date, by: -f.arrDay), operates(f, on: departureDate) else { return nil }
                return row(f, date: date, time: f.arr, offset: f.arrOff, other: f.o, shift: f.arrDay)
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
                   otherAirport: other, aircraft: f.eq, scheduled: scheduled, dayShift: shift)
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
