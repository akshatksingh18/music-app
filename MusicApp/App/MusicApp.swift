import SwiftUI

@main
struct MusicApp: App {
    @State private var player = PlayerController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(player: player)
        }
        .onChange(of: scenePhase) { _, phase in
            player.sceneChanged(to: phase)
        }
    }
}
