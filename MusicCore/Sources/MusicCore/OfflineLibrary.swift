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
    /// Downloaded because Akshat asked (a song or a list), so never removed to make room;
    /// nil or false for a song kept only because it was played to its end.
    public var requested: Bool?

    public var id: String { videoId }

    public init(videoId: String, title: String, artist: String, album: String = "", artworkURL: URL? = nil,
                duration: Double, bytes: Int, fileName: String, savedAt: Date, requested: Bool = false) {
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
        self.requested = requested
    }

    public var isRequested: Bool { requested == true }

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

    private enum CodingKeys: String, CodingKey { case songs }

    public init(songs: [SavedSong] = []) {
        self.songs = songs
    }

    /// Read entry by entry: a damaged song drops alone instead of every download vanishing.
    public init(from decoder: Decoder) throws {
        songs = try decoder.container(keyedBy: CodingKeys.self).lossyArray(of: SavedSong.self, forKey: .songs)
    }

    /// More songs' audio than this without an entry means the list, not the files, went missing.
    public static let mostStrayAudio = 3

    /// Files in the downloads folder that no song owns (its audio, artwork copy or lyrics), as
    /// a song moved in just before the app was closed leaves: removed on launch so their space
    /// is not lost unseen. Hidden files are left alone. None when the list was not read (an
    /// early launch can read no settings) or when more than `mostStrayAudio` songs' audio would
    /// go: those are downloads whose list was lost, never deleted.
    public func strayFiles(_ names: [String], listRead: Bool = true) -> [String] {
        guard listRead else { return [] }
        var owned = Set<String>()
        for song in songs {
            owned.formUnion([song.fileName, "\(song.videoId).jpg", "\(song.videoId).lyrics.json"])
        }
        let strays = names.filter { !$0.hasPrefix(".") && !owned.contains($0) }
        let audio = strays.filter { !$0.hasSuffix(".jpg") && !$0.hasSuffix(".lyrics.json") }
        return audio.count > Self.mostStrayAudio ? [] : strays
    }

    /// The saved list read late (launch read none) with the songs added since on top: the
    /// newer copy of a song wins.
    public func recovered(_ saved: OfflineLibrary) -> OfflineLibrary {
        var result = saved
        for song in songs.reversed() { result.add(song) }
        return result
    }

    /// Songs whose artwork copy is not among the folder's `names` but whose page artwork is known
    /// (https), newest first: their copy failed and is fetched again.
    public func missingArtwork(_ names: [String]) -> [SavedSong] {
        let present = Set(names)
        return songs.filter { $0.artworkURL?.scheme == "https" && !present.contains("\($0.videoId).jpg") }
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
        if let old {
            song.lastPlayedAt = max(song.lastPlayedAt, old.lastPlayedAt)
            if old.isRequested { song.requested = true }
        }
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

    /// A song kept from playing becomes one Akshat asked for (Download on a song already here).
    public mutating func markRequested(_ videoId: String) {
        guard let index = songs.firstIndex(where: { $0.videoId == videoId }) else { return }
        songs[index].requested = true
    }

    /// The tracks of a list still to download: not saved, not already waiting, each once.
    public func missing(_ items: [MediaItem], waiting: Set<String> = []) -> [MediaItem] {
        var seen = waiting
        return items.filter { item in
            guard item.isTrack, let id = item.videoId, !contains(id) else { return false }
            return seen.insert(id).inserted
        }
    }

    public mutating func played(_ videoId: String, at date: Date) {
        guard let index = songs.firstIndex(where: { $0.videoId == videoId }) else { return }
        songs[index].lastPlayedAt = date
    }

    /// The songs to delete so the songs kept from playing fit in `limit` bytes: not liked
    /// first, then liked, each least recently played first. Songs Akshat asked for and `keeping`
    /// (the song playing) are never chosen and do not count.
    public func overLimit(_ limit: Int, liked: Set<String>, keeping: String? = nil) -> [SavedSong] {
        let kept = songs.filter { !$0.isRequested }
        var total = kept.reduce(0) { $0 + $1.bytes }
        guard total > limit else { return [] }
        let candidates = kept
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

    /// Downloads not played (nor downloaded) since `cutoff`, least recently played first,
    /// leaving out `keeping` (the song playing): Downloads' tidy-up.
    public func unplayed(since cutoff: Date, keeping: String? = nil) -> [SavedSong] {
        songs.filter { $0.lastPlayedAt < cutoff && $0.savedAt < cutoff && $0.videoId != keeping }
            .sorted { $0.lastPlayedAt < $1.lastPlayedAt }
    }

    /// How many of `videoIds` are on the phone and the space they take.
    public func usage(of videoIds: Set<String>) -> (songs: Int, bytes: Int) {
        let present = songs.filter { videoIds.contains($0.videoId) }
        return (present.count, present.reduce(0) { $0 + $1.bytes })
    }

    /// Days without a play before Downloads offers to remove a download.
    public static let unplayedDays = 90

    /// Storage limits offered in Settings, in megabytes.
    public static let limitChoices = [500, 1_000, 2_000, 5_000, 10_000]
    public static let defaultLimitMB = 2_000
}
