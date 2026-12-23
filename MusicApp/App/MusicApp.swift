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
                .environment(model.colors)
                .tint(Color.appAccent)
                .preferredColorScheme(.dark)
                .task {
                    model.readWhatLaunchCouldNot()
                    QuickActions.refresh(model.library)
                }
        }
        .onChange(of: scenePhase) { _, phase in
            model.player.sceneChanged(to: phase)
            // Listens that waited (no connection) go when the app comes back.
            if phase == .active {
                model.readWhatLaunchCouldNot()
                model.music.scrobbler.flush()
                model.player.checkPageScripts()
                Task { await model.music.resumeOnOpening() }
            }
            if phase == .background {
                model.library.flushSaves()
                QuickActions.refresh(model.library)
                AutoBackup.runIfDue(model.library)
            }
        }
    }
}
