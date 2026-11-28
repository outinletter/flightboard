import SwiftUI

@main struct KERadarApp: App {
    @StateObject private var store = BoardStore()
    var body: some Scene {
        WindowGroup { RadarView().environmentObject(store).preferredColorScheme(.dark).tint(Theme.mint) }
    }
}
