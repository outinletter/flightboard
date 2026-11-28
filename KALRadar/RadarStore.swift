import Foundation
import SwiftUI

/// Board state. Everything is computed from the bundled timetable; the app makes no network requests.
@MainActor final class BoardStore: ObservableObject {
    let timetable: Timetable
    @Published var airport: String { didSet { UserDefaults.standard.set(airport, forKey: "board.airport"); dayOffset = 0 } }
    @Published var direction: Timetable.Direction = .departures
    @Published var dayOffset = 0          // 0 = today at the board airport
    @Published var search = ""
    @Published private(set) var now = Date()

    init(timetable: Timetable = .bundled) {
        self.timetable = timetable
        let saved = UserDefaults.standard.string(forKey: "board.airport") ?? "ICN"
        airport = timetable.airportCodes.contains(saved) ? saved : (timetable.airportCodes.first ?? "ICN")
    }

    var today: String { timetable.localDate(at: airport, now: now) }
    var date: String { Timetable.shift(today, by: dayOffset) ?? today }
    var canGoBack: Bool { dayOffset > 0 }
    var canGoForward: Bool { (timetable.coverage(of: airport)?.upperBound ?? today) > date && dayOffset < 30 }

    var rows: [Timetable.Row] {
        let all = timetable.board(airport: airport, direction: direction, date: date)
        guard let query = search.nonEmpty?.uppercased() else { return all }
        return all.filter { row in
            row.flightNumber.contains(query) || row.otherAirport.contains(query)
                || timetable.city(row.otherAirport).contains(query) || timetable.koreanCity(row.otherAirport).contains(query)
                || timetable.airlineName(row.airline).contains(query) || (timetable.airlines[row.airline]?.first ?? "").contains(query)
        }
    }
    /// Index of the first row still ahead of the current time (used to scroll the board).
    var nextIndex: Int? { dayOffset == 0 ? rows.firstIndex { $0.scheduled >= now } : nil }
    func hasPassed(_ row: Timetable.Row) -> Bool { row.scheduled < now }

    func tick() { now = Date() }
    func step(_ days: Int) { dayOffset = max(0, dayOffset + days) }
}
