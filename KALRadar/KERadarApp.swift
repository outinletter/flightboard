import SwiftUI

@main struct KERadarApp: App {
    @StateObject private var store = BoardStore()
    init() { Theme.applyAppearance() }
    var body: some Scene {
        WindowGroup {
            // NavigationStack (bar hidden) hosts the keyboard toolbar used by the search field.
            NavigationStack { RadarView().toolbar(.hidden, for: .navigationBar) }
                .environmentObject(store).preferredColorScheme(.dark).tint(Theme.mint)
        }
    }
}
