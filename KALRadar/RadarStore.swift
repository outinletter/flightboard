import Foundation
import SwiftUI

/// Board state. Everything is computed from the bundled timetable; the app makes no network requests.
/// Derived values (rows, flight results, dates) are cached and recomputed only when an input changes,
/// so redraws and scrolling don't rescan the whole timetable.
@MainActor final class BoardStore: ObservableObject {
    let timetable: Timetable
    @Published var airport: String {
        didSet { UserDefaults.standard.set(airport, forKey: "board.airport"); dayOffset = 0; refresh() }
    }
    @Published var direction: Timetable.Direction = .departures { didSet { refresh() } }
    @Published var dayOffset = 0 { didSet { refresh() } }          // 0 = today at the board airport
    @Published var search = "" { didSet { refresh() } }
    @Published var regionID: String? { didSet { refresh() } }      // nil = 전체
    @Published var airlineID: String? { didSet { refresh() } }     // nil = 모든 항공사
    enum BoardStyle: String { case standard, classic }
    /// 기본(파스텔 남색) or 클래식(검정·노랑 전광판). Saved on device.
    @Published var boardStyle: BoardStyle = BoardStyle(rawValue: UserDefaults.standard.string(forKey: "board.style") ?? "") ?? .classic {   // first launch: classic
        didSet { UserDefaults.standard.set(boardStyle.rawValue, forKey: "board.style"); Theme.isClassic = boardStyle == .classic; Theme.applyAppearance() }
    }
    @Published private(set) var now = Date()

    // Cached results
    @Published private(set) var rows: [Timetable.Row] = []
    @Published private(set) var flightResults: [String] = []
    /// Airlines on the current board (airport, direction, date, region), busiest first — for the airline filter.
    @Published private(set) var airlineCounts: [(code: String, count: Int)] = []
    private(set) var today = ""
    private(set) var date = ""
    private(set) var canGoForward = false
    private var rowsKey = ""
    private var resultsKey = ""
    private var coverageEnd: [String: String] = [:]
    private var localDates: [String: (minute: Int, date: String)] = [:]

    init(timetable: Timetable = .bundled) {
        self.timetable = timetable
        let saved = UserDefaults.standard.string(forKey: "board.airport") ?? "ICN"
        airport = timetable.airportCodes.contains(saved) ? saved : (timetable.airportCodes.first ?? "ICN")
        refresh()
    }

    var canGoBack: Bool { dayOffset > 0 }
    /// A search containing a digit is a flight-number lookup across the whole timetable, not a board filter.
    var flightQuery: String? { search.contains(where: \.isNumber) ? search.nonEmpty : nil }

    /// Today's date at an airport (cached per minute), for "next departure" and period labels.
    func todayAt(_ airport: String) -> String {
        let minute = Int(now.timeIntervalSince1970 / 60)
        if let hit = localDates[airport], hit.minute == minute { return hit.date }
        let value = timetable.localDate(at: airport, now: now)
        localDates[airport] = (minute, value)
        return value
    }

    /// Index of the first row still ahead of the current time (used to scroll the board).
    var nextIndex: Int? { dayOffset == 0 ? rows.firstIndex { $0.scheduled >= now } : nil }
    func hasPassed(_ row: Timetable.Row) -> Bool { row.scheduled < now }

    func tick() { now = Date(); refresh() }
    func step(_ days: Int) { dayOffset = max(0, dayOffset + days) }

    /// Recomputes cached values when one of their inputs changed.
    private func refresh() {
        today = todayAt(airport)
        date = Timetable.shift(today, by: dayOffset) ?? today
        if coverageEnd[airport] == nil { coverageEnd[airport] = timetable.coverage(of: airport)?.upperBound ?? today }
        canGoForward = (coverageEnd[airport] ?? today) > date && dayOffset < 30

        let key = [airport, direction.rawValue, date, search, regionID ?? "", airlineID ?? ""].joined(separator: "|")
        if key != rowsKey { rowsKey = key; rows = computeRows() }
        let resultsKeyNow = (flightQuery ?? "") + "|" + (regionID ?? "") + "|" + (airlineID ?? "")
        if resultsKeyNow != resultsKey { resultsKey = resultsKeyNow; flightResults = computeFlightResults() }
    }

    private func computeRows() -> [Timetable.Row] {
        let all = timetable.board(airport: airport, direction: direction, date: date)
        let inRegion = timetable.region(regionID).map { Set($0.airports) }
        let regional = inRegion.map { set in all.filter { set.contains($0.otherAirport) } } ?? all
        var counts: [String: Int] = [:]
        for row in regional { counts[row.airline, default: 0] += 1 }
        airlineCounts = counts.map { (code: $0.key, count: $0.value) }.sorted { ($0.count, $1.code) > ($1.count, $0.code) }
        let byAirline = airlineID.map { a in regional.filter { $0.airline == a } } ?? regional
        guard flightQuery == nil, let query = search.nonEmpty?.uppercased() else { return byAirline }
        return byAirline.filter { row in
            row.flightNumber.contains(query) || row.otherAirport.contains(query)
                || timetable.city(row.otherAirport).contains(query) || timetable.koreanCity(row.otherAirport).contains(query)
                || timetable.airlineName(row.airline).contains(query) || (timetable.airlines[row.airline]?.first ?? "").contains(query)
        }
    }
    private func computeFlightResults() -> [String] {
        guard let query = flightQuery else { return [] }
        let matches = timetable.flightNumbers(matching: query)
        var filtered = timetable.region(regionID).map { region in matches.filter { timetable.flight($0, touches: region) } } ?? matches
        if let a = airlineID { filtered = filtered.filter { $0.hasPrefix(a) } }
        return Array(filtered.prefix(60))
    }
}
