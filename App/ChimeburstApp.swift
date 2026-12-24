import SwiftUI

@main
struct ChimeburstApp: App {
    @StateObject private var game = Game()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView(game: game)
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
        }
        .onChange(of: scenePhase) { _, phase in
            game.isActive = phase == .active
        }
    }
}
