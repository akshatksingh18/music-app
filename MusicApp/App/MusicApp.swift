import SwiftUI

@main
struct MusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    private let model = AppModel.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model.player)
                .environment(model.library)
                .environment(model.music)
                .environment(model.screens)
                .tint(Color.appAccent)
                .preferredColorScheme(.dark)
                .task {
                    // On screen, so unlocked: what launch could not read is read now.
                    model.library.readFileAgain()
                    model.player.downloads.readListAgain()
                    QuickActions.refresh(model.library)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            model.player.sceneChanged(to: phase)
            // Listens that waited (no connection) go when the app comes back.
            if phase == .active {
                model.library.readFileAgain()
                model.music.scrobbler.flush()
                model.player.downloads.readListAgain()
            }
            if phase == .background {
                model.library.flushSaves()
                QuickActions.refresh(model.library)
                AutoBackup.runIfDue(model.library)
            }
        }
    }
}
