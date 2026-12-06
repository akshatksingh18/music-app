import Foundation

/// What a catalogue entry is, which decides what tapping it does.
public enum ItemKind: String, Codable, Hashable, Sendable {
    case song, video, album, playlist, artist, unknown
}

/// One song, video, album, playlist or artist from YouTube Music, or from the phone's library.
public struct MediaItem: Codable, Hashable, Sendable, Identifiable {
    public var kind: ItemKind
    public var title: String
    /// The line under the title without YouTube's type label ("Song", "Album"…).
    public var subtitle: String
    public var artist: String
    public var album: String
    public var thumbnail: URL?
    public var videoId: String?
    /// A list that plays: an album's or playlist's own list, or a song's radio.
    public var playlistId: String?
    public var browseId: String?
    public var duration: TimeInterval?

    public init(
        kind: ItemKind, title: String, subtitle: String = "", artist: String = "", album: String = "",
        thumbnail: URL? = nil, videoId: String? = nil, playlistId: String? = nil, browseId: String? = nil,
        duration: TimeInterval? = nil
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.artist = artist
        self.album = album
        self.thumbnail = thumbnail
        self.videoId = videoId
        self.playlistId = playlistId
        self.browseId = browseId
        self.duration = duration
    }

    public var id: String { videoId ?? playlistId ?? browseId ?? "\(kind.rawValue):\(title)" }

    /// Songs and videos play one by one; the rest are lists.
    public var isTrack: Bool { kind == .song || kind == .video }

    /// The radio YouTube Music builds from a song.
    public var radioPlaylistId: String? { videoId.map { "RDAMVM\($0)" } }

    /// The same Google-hosted image at another size (YouTube Music's `=wN-hN` suffix).
    public func artwork(size: Int) -> URL? {
        guard let url = thumbnail else { return nil }
        let text = url.absoluteString
        guard let range = text.range(of: #"=w\d+-h\d+"#, options: .regularExpression) else { return url }
        return URL(string: text.replacingCharacters(in: range, with: "=w\(size)-h\(size)"))
    }
}

/// A titled row of items, as YouTube Music's home and mood pages arrange them.
public struct Shelf: Codable, Hashable, Sendable, Identifiable {
    public enum Style: String, Codable, Sendable { case cards, rows }

    public var title: String
    public var items: [MediaItem]
    public var style: Style

    public init(title: String, items: [MediaItem], style: Style) {
        self.title = title
        self.items = items
        self.style = style
    }

    public var id: String { "\(title)|\(items.first?.id ?? "")" }
}

/// Search results grouped the way the Search screen shows them.
public struct SearchResults: Hashable, Sendable {
    public var top: MediaItem?
    public var songs: [MediaItem] = []
    public var videos: [MediaItem] = []
    public var albums: [MediaItem] = []
    public var artists: [MediaItem] = []
    public var playlists: [MediaItem] = []

    public init(top: MediaItem? = nil) {
        self.top = top
    }

    public var isEmpty: Bool {
        top == nil && songs.isEmpty && videos.isEmpty && albums.isEmpty && artists.isEmpty && playlists.isEmpty
    }
}

/// The search filters YouTube Music offers, with the request parameters its own app sends
/// (the values Kaset uses, MIT licence).
public enum SearchFilter: String, CaseIterable, Sendable {
    case all, songs, albums, artists, playlists

    public var title: String {
        switch self {
        case .all: "All"
        case .songs: "Songs"
        case .albums: "Albums"
        case .artists: "Artists"
        case .playlists: "Playlists"
        }
    }

    public var params: String? {
        switch self {
        case .all: nil
        case .songs: "EgWKAQIIAWoMEA4QChADEAQQCRAF"
        case .albums: "EgWKAQIYAWoMEA4QChADEAQQCRAF"
        case .artists: "EgWKAQIgAWoMEA4QChADEAQQCRAF"
        case .playlists: "EgWKAQIoAWoMEA4QChADEAQQCRAF"
        }
    }
}

/// One entry of the page's play queue.
public struct QueueEntry: Hashable, Sendable, Identifiable {
    public var item: MediaItem
    public var isCurrent: Bool
    public var index: Int

    public init(item: MediaItem, isCurrent: Bool, index: Int) {
        self.item = item
        self.isCurrent = isCurrent
        self.index = index
    }

    public var id: String { "\(index)|\(item.id)" }
}

/// The page's queue: the list it plays from and its entries in order.
public struct QueuePage: Hashable, Sendable {
    public var playlistId: String?
    public var entries: [QueueEntry]

    public init(playlistId: String?, entries: [QueueEntry]) {
        self.playlistId = playlistId
        self.entries = entries
    }

    /// The entries after the one playing (all of them if none is marked).
    public var upcoming: [QueueEntry] {
        guard let current = entries.firstIndex(where: \.isCurrent) else { return entries }
        return Array(entries[(current + 1)...])
    }
}

/// A mood or genre button and the page it opens.
public struct Mood: Hashable, Sendable, Identifiable {
    public var title: String
    public var browseId: String
    public var params: String?
    /// The stripe colour YouTube Music gives it, as 0xAARRGGBB.
    public var color: UInt32

    public init(title: String, browseId: String, params: String?, color: UInt32) {
        self.title = title
        self.browseId = browseId
        self.params = params
        self.color = color
    }

    public var id: String { "\(browseId)|\(params ?? "")" }
}

public struct MoodGroup: Hashable, Sendable, Identifiable {
    public var title: String
    public var moods: [Mood]

    public init(title: String, moods: [Mood]) {
        self.title = title
        self.moods = moods
    }

    public var id: String { title }
}
