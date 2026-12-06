import SwiftUI

@main
struct MusicApp: App {
    @State private var player: PlayerController
    @State private var library: LibraryStore
    @State private var music: MusicService
    @State private var screens = AppScreens()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let player = PlayerController()
        let library = LibraryStore()
        _player = State(initialValue: player)
        _library = State(initialValue: library)
        _music = State(initialValue: MusicService(player: player, library: library))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(player)
                .environment(library)
                .environment(music)
                .environment(screens)
                .tint(Color.appAccent)
                .preferredColorScheme(.dark)
        }
        .onChange(of: scenePhase) { _, phase in
            player.sceneChanged(to: phase)
        }
    }
}
