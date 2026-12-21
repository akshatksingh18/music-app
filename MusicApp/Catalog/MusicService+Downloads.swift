import Foundation
import MusicCore

/// Downloads Akshat asks for, Spotify-style: a song, an album, a playlist or liked songs. The
/// songs queue in `Downloader`; this side finds a list's songs, reports how far a list is, keeps
/// downloaded phone lists in step as songs are added, and keeps each download's lyrics.
extension MusicService {
    enum DownloadStatus {
        case none, some, queued, done
    }

    /// Wired once from `init`: lyrics follow each download, and kept lists (and the account,
    /// when it syncs) follow the library.
    func wireDownloads() {
        player.downloader.onDownloaded = { [weak self] item in
            Task { await self?.keepLyrics(for: item) }
        }
        library.onChange = { [weak self] in
            self?.syncDownloadedLists()
            self?.accountSync.kick()
        }
        syncDownloadedLists()
    }

    /// How much of a list is on the phone, or whether it is downloading.
    func downloadStatus(of tracks: [MediaItem]) -> DownloadStatus {
        let ids = tracks.filter(\.isTrack).compactMap(\.videoId)
        guard !ids.isEmpty else { return .none }
        let saved = ids.filter { player.downloads.contains($0) }.count
        if saved == ids.count { return .done }
        if ids.contains(where: { player.downloader.isQueued($0) }) { return .queued }
        return saved > 0 ? .some : .none
    }

    /// Downloads songs; with a phone list's ID (Liked songs, a phone playlist), songs added to
    /// that list later download too.
    func download(_ tracks: [MediaItem], listId: String? = nil) {
        // A phone list downloads whole, as in Spotify, even while a search narrows what shows.
        if let listId, let all = phoneTracks(ofList: listId) {
            player.downloads.keepList(listId, songs: all.compactMap(\.videoId))
            player.downloader.enqueue(all)
        } else {
            player.downloader.enqueue(tracks)
        }
    }

    /// Downloads a song, or every song of a list (an album or playlist page is loaded first).
    func download(_ item: MediaItem) {
        if item.isTrack {
            download([item])
        } else if let listId = item.browseId, let tracks = phoneTracks(ofList: listId) {
            download(tracks, listId: listId)
        } else if let browseId = item.browseId {
            Task {
                guard let page = try? await fullCollection(browseId) else {
                    library.notify("Couldn’t load \(item.title). Try Download again.")
                    player.record("Downloads: \(item.title) did not load, so nothing was queued")
                    return
                }
                let tracks = downloadTracks(of: page)
                player.downloads.remember(OfflineGroup(id: browseId, title: page.title, kind: page.kind,
                    ids: tracks.compactMap(\.videoId), completeList: page.continuation == nil))
                download(tracks)
            }
        }
    }

    /// An album's tracks carry neither its name nor its artwork; downloads keep both.
    func downloadTracks(of page: CollectionPage) -> [MediaItem] {
        page.tracks.map { track in
            var track = track
            if page.kind == .album, track.album.isEmpty { track.album = page.title }
            if track.thumbnail == nil { track.thumbnail = page.thumbnail }
            if track.artist.isEmpty { track.artist = page.artist }
            return track
        }
    }

    /// The songs of the phone's own lists (liked songs, phone playlists, On repeat for Smart
    /// downloads) by their list ID.
    func phoneTracks(ofList listId: String) -> [MediaItem]? {
        if listId == LocalLibrary.likedListId { return library.library.liked }
        if listId == Mixes.onRepeatListId {
            return library.library.playable(Mixes.onRepeat(history: library.library.history, now: Date()))
        }
        let item = MediaItem(kind: .playlist, title: "", browseId: listId)
        if let id = item.phonePlaylistId { return library.playlist(id)?.items }
        return nil
    }

    /// Smart downloads: On repeat (the songs played most in 30 days) kept on the phone; songs
    /// that join it download too. Turning it off keeps what is already downloaded.
    var keepsOnRepeat: Bool { player.downloads.isKept(Mixes.onRepeatListId) }

    func setKeepsOnRepeat(_ on: Bool) {
        if on {
            download(phoneTracks(ofList: Mixes.onRepeatListId) ?? [], listId: Mixes.onRepeatListId)
            player.record("Smart downloads: On repeat kept on the phone")
        } else {
            player.downloads.dropList(Mixes.onRepeatListId)
        }
    }

    func cancelDownloads(_ tracks: [MediaItem], listId: String? = nil) {
        if let listId { player.downloads.dropList(listId) }
        player.downloader.cancel(tracks)
    }

    /// Removes songs' downloads from the phone (and stops any still queued).
    func removeDownloads(_ tracks: [MediaItem], listId: String? = nil) {
        cancelDownloads(tracks, listId: listId)
        for videoId in tracks.compactMap(\.videoId) where player.downloads.contains(videoId) {
            if player.playsSavedFile, player.state.videoId == videoId { player.stopSaved() }
            player.downloads.remove(videoId)
        }
    }

    /// Songs added to a downloaded phone list download too; a deleted list is forgotten.
    func syncDownloadedLists() {
        var tracksById: [String: MediaItem] = [:]
        let added = player.downloads.syncLists { [self] listId in
            guard let tracks = phoneTracks(ofList: listId) else { return nil }
            for track in tracks { if let id = track.videoId { tracksById[id] = track } }
            return tracks.compactMap(\.videoId)
        }
        let items = added.compactMap { tracksById[$0] }
        if !items.isEmpty { player.downloader.enqueue(items) }
    }

    /// Keeps a downloaded song's lyrics beside it, so they show with no connection.
    func keepLyrics(for item: MediaItem) async {
        guard let videoId = item.videoId, player.canStream,
              let lyrics = try? await songLyrics(for: item),
              let data = try? JSONEncoder().encode(lyrics) else { return }
        player.downloads.saveLyrics(data, of: videoId)
    }
}
