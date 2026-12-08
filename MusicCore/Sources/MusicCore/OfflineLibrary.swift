import Foundation

/// A song saved on the phone for offline listening: a whole song the page played, its audio
/// repackaged as a file iOS plays.
public struct SavedSong: Codable, Equatable, Identifiable, Sendable {
    public var videoId: String
    public var title: String
    public var artist: String
    public var album: String
    /// The artwork the page named (remote); a copy is kept beside the audio.
    public var artworkURL: URL?
    public var duration: Double
    public var bytes: Int
    /// The audio file's name in the downloads folder.
    public var fileName: String
    public var savedAt: Date
    public var lastPlayedAt: Date

    public var id: String { videoId }

    public init(videoId: String, title: String, artist: String, album: String = "", artworkURL: URL? = nil,
                duration: Double, bytes: Int, fileName: String, savedAt: Date) {
        self.videoId = videoId
        self.title = title
        self.artist = artist
        self.album = album
        self.artworkURL = artworkURL
        self.duration = duration
        self.bytes = bytes
        self.fileName = fileName
        self.savedAt = savedAt
        self.lastPlayedAt = savedAt
    }

    /// The song as a library item; `thumbnail` is the local artwork copy when there is one.
    public func item(thumbnail: URL?) -> MediaItem {
        MediaItem(kind: .song, title: title, subtitle: artist, artist: artist, album: album,
                  thumbnail: thumbnail ?? artworkURL, videoId: videoId, duration: duration)
    }
}

/// The songs saved for offline listening, newest first, kept under a size limit: when over it,
/// songs that are not liked go first, least recently played first; liked songs go last.
public struct OfflineLibrary: Codable, Equatable, Sendable {
    public private(set) var songs: [SavedSong] = []

    public init(songs: [SavedSong] = []) {
        self.songs = songs
    }

    public var totalBytes: Int { songs.reduce(0) { $0 + $1.bytes } }

    public func song(_ videoId: String?) -> SavedSong? {
        guard let videoId else { return nil }
        return songs.first { $0.videoId == videoId }
    }

    public func contains(_ videoId: String?) -> Bool { song(videoId) != nil }

    /// Adds a song, replacing an earlier copy of it; returns the replaced one.
    @discardableResult
    public mutating func add(_ song: SavedSong) -> SavedSong? {
        let old = remove(song.videoId)
        var song = song
        if let old { song.lastPlayedAt = max(song.lastPlayedAt, old.lastPlayedAt) }
        songs.insert(song, at: 0)
        return old
    }

    @discardableResult
    public mutating func remove(_ videoId: String) -> SavedSong? {
        guard let index = songs.firstIndex(where: { $0.videoId == videoId }) else { return nil }
        return songs.remove(at: index)
    }

    public mutating func removeAll() -> [SavedSong] {
        defer { songs = [] }
        return songs
    }

    public mutating func played(_ videoId: String, at date: Date) {
        guard let index = songs.firstIndex(where: { $0.videoId == videoId }) else { return }
        songs[index].lastPlayedAt = date
    }

    /// The songs to delete so the rest fit in `limit` bytes: not liked first, then liked, each
    /// least recently played first. `keeping` (the song playing) is never chosen.
    public func overLimit(_ limit: Int, liked: Set<String>, keeping: String? = nil) -> [SavedSong] {
        var total = totalBytes
        guard total > limit else { return [] }
        let candidates = songs
            .filter { $0.videoId != keeping }
            .sorted {
                let likedA = liked.contains($0.videoId), likedB = liked.contains($1.videoId)
                if likedA != likedB { return !likedA }
                return $0.lastPlayedAt < $1.lastPlayedAt
            }
        var removed: [SavedSong] = []
        for song in candidates where total > limit {
            removed.append(song)
            total -= song.bytes
        }
        return removed
    }

    /// Storage limits offered in Settings, in megabytes.
    public static let limitChoices = [500, 1_000, 2_000, 5_000, 10_000]
    public static let defaultLimitMB = 2_000
}
