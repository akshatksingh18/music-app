import Foundation
import MusicCore

/// A whole album or playlist from its menu: Play next, Add to queue, Add to playlist and Like
/// all. The songs come from the phone for phone lists, else from the list's page (all of it).
extension MusicService {
    /// Songs picked in the queue go to its front, in their order.
    func moveQueuedToFront(_ offsets: IndexSet) {
        upNext.moveQueuedToFront(offsets)
        syncUpNext()
    }

    func shuffleQueued() {
        var generator = SystemRandomNumberGenerator()
        upNext.shuffleQueued(using: &generator)
        syncUpNext()
    }

    /// Puts the queued songs in an order, with Undo.
    func sortQueued(_ order: UpNext.QueueOrder) {
        let earlier = upNext.queued
        upNext.sortQueued(order)
        syncUpNext()
        library.notify("Queue sorted: \(order.rawValue)") { [weak self] in
            self?.restoreQueued(earlier)
        }
    }

    /// Swaps the queued songs with the other queue's, with Undo (switching back).
    func switchQueues() {
        let bringing = upNext.aside.count
        upNext.switchQueues()
        syncUpNext()
        let note = bringing == 0 ? "Queue set aside (\(MusicService.songs(upNext.aside.count)))"
            : "Switched to your other queue (\(MusicService.songs(bringing)))"
        library.notify(note) { [weak self] in
            self?.upNext.switchQueues()
            self?.syncUpNext()
        }
    }

    /// Takes the artist's songs out of the queued songs, with a note of how many.
    func removeQueued(byArtist artist: String) {
        let earlier = upNext.queued
        let removed = upNext.removeQueued(byArtist: artist)
        syncUpNext()
        library.notify("Removed \(MusicService.songs(removed)) by \(artist) from the queue") { [weak self] in
            self?.restoreQueued(earlier)
        }
    }

    /// Takes the queued songs from this song's album out of the queue, with Undo.
    func removeQueued(fromAlbumOf item: MediaItem) {
        let earlier = upNext.queued
        let removed = upNext.removeQueued(fromAlbumOf: item)
        syncUpNext()
        library.notify("Removed \(MusicService.songs(removed)) from \(item.album.isEmpty ? "its album" : item.album) from the queue") { [weak self] in
            self?.restoreQueued(earlier)
        }
    }

    /// The songs of an album or playlist; nil when its page did not load.
    func tracks(of item: MediaItem) async -> [MediaItem]? {
        guard let browseId = item.browseId else { return nil }
        if let tracks = phoneTracks(ofList: browseId) { return tracks }
        guard let page = try? await fullCollection(browseId) else { return nil }
        return downloadTracks(of: page)
    }

    /// Puts a list's songs after the song playing (`next`) or at the end of the queue; with
    /// nothing playing, plays the list.
    func queue(_ item: MediaItem, next: Bool) {
        Task {
            guard let tracks = await tracks(of: item) else { return library.notify("\(item.title) did not load") }
            let songs = library.library.playable(tracks)
            guard !songs.isEmpty else { return library.notify("\(item.title) has no songs to play") }
            queue(songs: songs, name: item.title, source: item, next: next)
        }
    }

    /// Puts songs after the song playing (`next`) or at the end of the queue; with nothing
    /// playing, plays them.
    func queue(songs: [MediaItem], name: String, source: MediaItem? = nil, next: Bool) {
        let songs = library.library.playable(songs)
        guard !songs.isEmpty else { return }
        if nowPlayingItem == nil, !player.state.adShowing {
            play(list: songs, startingAt: 0, name: name, source: source)
            return
        }
        let added = next ? upNext.playNext(songs) : upNext.add(songs)
        guard added > 0 else {
            library.notify("Queue is full", opensQueue: true)
            return
        }
        syncUpNext()
        library.notify(next ? "\(Self.songs(added)) play next" : "Added \(Self.songs(added)) to the queue", opensQueue: true)
    }

    /// Adds a list's songs to a phone playlist, or to a new one named after it (`playlist` nil).
    func addSongs(of item: MediaItem, toPlaylist playlist: UUID?) {
        Task {
            guard let tracks = await tracks(of: item) else { return library.notify("\(item.title) did not load") }
            if let playlist {
                let added = library.add(tracks, toPlaylist: playlist)
                library.notify("Added \(Self.songs(added)) to \(library.playlist(playlist)?.name ?? "the playlist")")
            } else {
                library.createPlaylist(named: item.title, items: tracks.filter { $0.videoId != nil })
                library.notify("Made the playlist \(item.title)")
            }
        }
    }

    /// Likes every song of a list (songs already liked stay where they are).
    func likeSongs(of item: MediaItem) {
        Task {
            guard let tracks = await tracks(of: item) else { return library.notify("\(item.title) did not load") }
            let added = library.like(tracks)
            library.notify(added == 0 ? "Every song was already liked" : "Liked \(Self.songs(added))")
        }
    }

    static func songs(_ count: Int) -> String { count == 1 ? "1 song" : "\(count) songs" }
}
