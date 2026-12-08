import MusicCore

/// Downloads Akshat asks for, Spotify-style: a song, an album, a playlist or liked songs. The
/// songs queue in `Downloader`; this side finds a list's songs and reports how far a list is.
extension MusicService {
    enum DownloadStatus {
        case none, some, queued, done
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

    func download(_ tracks: [MediaItem]) {
        player.downloader.enqueue(tracks)
    }

    /// Downloads a song, or every song of a list (an album or playlist page is loaded first).
    func download(_ item: MediaItem) {
        if item.isTrack {
            download([item])
        } else if let tracks = phoneTracks(of: item) {
            download(tracks)
        } else if let browseId = item.browseId {
            Task {
                guard let page = try? await collection(browseId) else {
                    player.record("Downloads: \(item.title) did not load, so nothing was queued")
                    return
                }
                download(downloadTracks(of: page))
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

    /// The songs of the phone's own lists (liked songs, phone playlists).
    func phoneTracks(of item: MediaItem) -> [MediaItem]? {
        if item.browseId == LocalLibrary.likedListId { return library.library.liked }
        if let id = item.phonePlaylistId { return library.playlist(id)?.items }
        return nil
    }

    func cancelDownloads(_ tracks: [MediaItem]) {
        player.downloader.cancel(tracks)
    }

    /// Removes a list's downloaded songs from the phone (and stops any still queued).
    func removeDownloads(_ tracks: [MediaItem]) {
        cancelDownloads(tracks)
        for videoId in tracks.compactMap(\.videoId) where player.downloads.contains(videoId) {
            if player.playsSavedFile, player.state.videoId == videoId { player.stopSaved() }
            player.downloads.remove(videoId)
        }
    }
}
