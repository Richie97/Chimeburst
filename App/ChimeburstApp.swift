import ChimeRules
import SwiftUI

@main
struct ChimeburstApp: App {
    @UIApplicationDelegateAdaptor(Turning.self) private var turning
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

/// Says when the game may turn on its side: see `Stage.turns`.
final class Turning: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard let size = window?.bounds.size ?? window?.windowScene?.effectiveGeometry.coordinateSpace.bounds.size, size != .zero else { return .portrait }
        return Stage.turns(size) ? .all : .portrait
    }
}
