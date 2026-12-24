import Foundation

/// The app's one set of objects, shared by the window, Siri and Shortcuts actions and the icon's
/// quick actions (which can arrive before or without a window).
@MainActor
final class AppModel {
    static let shared = AppModel()

    let player: PlayerController
    let library: LibraryStore
    let music: MusicService
    let screens = AppScreens()
    /// The playing song's colours, for the mini player, the player and the pages' glow.
    let colors = SongColors()

    private init() {
        assert(AppDelegate.launched, "web views made before the app has launched crash on touch")
        #if DEBUG && targetEnvironment(simulator)
        DemoLibrary.writeIfAsked()
        #endif
        player = PlayerController()
        library = LibraryStore()
        music = MusicService(player: player, library: library)
        // Liked songs are the last downloads deleted to make room.
        player.downloads.likedIds = { [library] in Set(library.library.liked.compactMap(\.videoId)) }
    }

    /// On screen, so unlocked: what launch could not read (before the first unlock after a
    /// restart, settings and files read empty) is read now, keeping what changed meanwhile.
    func readWhatLaunchCouldNot() {
        library.readFileAgain()
        player.downloads.readListAgain()
        player.downloader.readQueueAgain()
        music.scrobbler.readAgain()
        player.readSettingsAgain()
        music.readListProgressAgain()
        music.readUpNextAgain()
        music.accountSync.readAgain()
    }
}
