import SwiftUI

@main
struct MusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    /// Only for closures that run after launch, never while `body` is built (`AppWindow` says why).
    private var model: AppModel { .shared }

    var body: some Scene {
        WindowGroup {
            AppWindow()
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

/// The window's content. The app's objects, with their web pages, are first made in this view's
/// body: a web view made before iOS has started the app (in `MusicApp` itself or its scene)
/// crashes on the first touch of the page.
private struct AppWindow: View {
    var body: some View {
        let model = AppModel.shared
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
}
