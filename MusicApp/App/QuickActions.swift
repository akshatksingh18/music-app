import AppIntents
import UIKit

/// The actions on the app icon's long-press menu, rebuilt each time the app goes to the
/// background: Search, Liked songs, Resume (with the last song) and a mix for this time.
@MainActor
enum QuickActions {
    enum Kind: String {
        case search, liked, resume, mix
    }

    static func refresh(_ library: LibraryStore) {
        var items: [UIApplicationShortcutItem] = [
            UIApplicationShortcutItem(type: Kind.search.rawValue, localizedTitle: "Search",
                                      localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "magnifyingglass")),
        ]
        if let last = library.library.history.first?.item {
            items.append(UIApplicationShortcutItem(type: Kind.resume.rawValue, localizedTitle: "Resume",
                                                   localizedSubtitle: last.title, icon: UIApplicationShortcutIcon(systemImageName: "play.fill")))
        }
        if !library.library.liked.isEmpty {
            items.append(UIApplicationShortcutItem(type: Kind.liked.rawValue, localizedTitle: "Shuffle liked songs",
                                                   localizedSubtitle: MusicService.songs(library.library.liked.count),
                                                   icon: UIApplicationShortcutIcon(systemImageName: "heart.fill")))
        }
        if library.library.history.count >= 10 {
            items.append(UIApplicationShortcutItem(type: Kind.mix.rawValue, localizedTitle: "Mix for now",
                                                   localizedSubtitle: "Songs you play at this time",
                                                   icon: UIApplicationShortcutIcon(systemImageName: "sparkles")))
        }
        UIApplication.shared.shortcutItems = items
        // Siri's "Play <playlist>" phrase learns the playlist names from here.
        MusicAppShortcuts.updateAppShortcutParameters()
    }

    /// Runs a quick action: screens at once, music once the page is ready.
    static func perform(_ type: String) {
        guard let kind = Kind(rawValue: type) else { return }
        let model = AppModel.shared
        // Opened for this, not to carry on.
        model.music.openedOnce = true
        switch kind {
        case .search:
            model.screens.showPlayer = false
            model.screens.showQueue = false
            model.screens.showDockQueue = false
            model.screens.playerAfterQueue = false
            model.screens.pendingQueue = false
            model.screens.showRelated = false
            model.screens.settingsRequest = nil
            model.screens.showPage = false
            model.screens.searchPath = []
            model.screens.tab = .search
        case .liked, .resume, .mix:
            Task {
                guard await model.music.waitUntilReady() else { return }
                switch kind {
                case .liked: model.music.playLiked(shuffled: true)
                case .resume: model.music.resume()
                case .mix: if model.music.play(mix: .timeOfDay) == nil { model.music.play(mix: .recent) }
                case .search: break
                }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// iOS has started the app, so web views may be made (`AppModel`).
    private(set) static var launched = false

    func application(
        _ application: UIApplication,
        willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        Self.launched = true
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        // A cold launch from a quick action hands it over here, not to the scene delegate.
        if let item = options.shortcutItem {
            QuickActions.perform(item.type)
        }
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = QuickActionSceneDelegate.self
        return configuration
    }
}

/// Receives quick actions while the app is already running.
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(
        _ windowScene: UIWindowScene,
        performActionFor shortcutItem: UIApplicationShortcutItem,
        completionHandler: @escaping (Bool) -> Void
    ) {
        QuickActions.perform(shortcutItem.type)
        completionHandler(true)
    }
}
