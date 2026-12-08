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

    private init() {
        player = PlayerController()
        library = LibraryStore()
        music = MusicService(player: player, library: library)
        // Liked songs are the last downloads deleted to make room.
        player.downloads.likedIds = { [library] in Set(library.library.liked.compactMap(\.videoId)) }
    }
}
