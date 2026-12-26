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
    /// The pages of the song's artist and album, when YouTube Music links them.
    public var artistId: String?
    public var albumId: String?
    /// Marked explicit by YouTube Music; nil in a library saved before the app read it.
    public var isExplicit: Bool?

    public init(
        kind: ItemKind, title: String, subtitle: String = "", artist: String = "", album: String = "",
        thumbnail: URL? = nil, videoId: String? = nil, playlistId: String? = nil, browseId: String? = nil,
        duration: TimeInterval? = nil, artistId: String? = nil, albumId: String? = nil, isExplicit: Bool? = nil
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
        self.artistId = artistId
        self.albumId = albumId
        self.isExplicit = isExplicit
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
    /// The shelf's "More" page (YouTube Music's see-all), when it has one.
    public var more: ShelfLink?
    /// The small line over the title ("Similar to") and the picture beside it, on shelves about
    /// one artist or song.
    public var strapline: String?
    public var picture: URL?

    public init(title: String, items: [MediaItem], style: Style, more: ShelfLink? = nil, strapline: String? = nil, picture: URL? = nil) {
        self.title = title
        self.items = items
        self.style = style
        self.more = more
        self.strapline = strapline
        self.picture = picture
    }

    public var id: String { "\(title)|\(items.first?.id ?? "")" }
}

/// Where a shelf's "More" leads: a `browse` with optional params, and YouTube Music's page type
/// (`MUSIC_PAGE_TYPE_PLAYLIST`, `…_ALBUM`, `…_ARTIST`, `…_ARTIST_DISCOGRAPHY`, or none for a
/// page of shelves or a grid).
public struct ShelfLink: Codable, Hashable, Sendable {
    public var browseId: String
    public var params: String?
    public var pageType: String?

    public init(browseId: String, params: String? = nil, pageType: String? = nil) {
        self.browseId = browseId
        self.params = params
        self.pageType = pageType
    }

    /// An album or playlist page, opened as one.
    public var isList: Bool { pageType == "MUSIC_PAGE_TYPE_PLAYLIST" || pageType == "MUSIC_PAGE_TYPE_ALBUM" }
    /// An artist's own page; with params the artist link is a list of its playlists or videos.
    public var isArtist: Bool { pageType == "MUSIC_PAGE_TYPE_ARTIST" && params == nil }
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
    case all, songs, albums, artists, playlists, videos

    public var title: String {
        switch self {
        case .all: "All"
        case .songs: "Songs"
        case .albums: "Albums"
        case .artists: "Artists"
        case .playlists: "Playlists"
        case .videos: "Videos"
        }
    }

    public var params: String? {
        switch self {
        case .all, .videos: nil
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
    /// The song's lyrics page, when it has one.
    public var lyricsBrowseId: String?
    /// The song's Related page (the player's Related tab), when it has one.
    public var relatedBrowseId: String?
    /// A radio's tunings (Popular, Discover, Deep cuts…); empty for other lists.
    public var tunings: [RadioTuning]

    public init(playlistId: String?, entries: [QueueEntry], lyricsBrowseId: String? = nil,
                relatedBrowseId: String? = nil, tunings: [RadioTuning] = []) {
        self.playlistId = playlistId
        self.entries = entries
        self.lyricsBrowseId = lyricsBrowseId
        self.relatedBrowseId = relatedBrowseId
        self.tunings = tunings
    }

    /// The entry playing, as a library item with its artist and album links.
    public var current: MediaItem? { entries.first(where: \.isCurrent)?.item }

    /// The entries after the one playing (all of them if none is marked).
    public var upcoming: [QueueEntry] {
        guard let current = entries.firstIndex(where: \.isCurrent) else { return entries }
        return Array(entries[(current + 1)...])
    }

    /// The entries before the one playing (none if none is marked).
    public var earlier: [QueueEntry] {
        entries.firstIndex(where: \.isCurrent).map { Array(entries[..<$0]) } ?? []
    }

    /// The same queue once `videoId`, one of its songs, plays; nil when it is not in it. YouTube
    /// Music orders a radio anew for each song asked about, while its player keeps to the first
    /// order, so the queue shown keeps to it too.
    /// Its lyrics and Related pages were the earlier song's, so they go until it is asked again.
    public func moved(to videoId: String) -> QueuePage? {
        let current = entries.firstIndex(where: \.isCurrent) ?? 0
        guard let place = entries.indices.first(where: { $0 >= current && entries[$0].item.videoId == videoId })
                ?? entries.firstIndex(where: { $0.item.videoId == videoId }) else { return nil }
        var page = self
        page.lyricsBrowseId = nil
        page.relatedBrowseId = nil
        page.entries = entries.enumerated().map { QueueEntry(item: $0.element.item, isCurrent: $0.offset == place, index: $0.offset) }
        return page
    }

    /// This queue with a newer answer's lyrics and Related pages, and its songs at the end when
    /// few are left here.
    public func refreshed(with newer: QueuePage, fewerThan few: Int = 5) -> QueuePage {
        var page = self
        page.lyricsBrowseId = newer.lyricsBrowseId
        page.relatedBrowseId = newer.relatedBrowseId
        if page.tunings.isEmpty { page.tunings = newer.tunings }
        guard upcoming.count < few else { return page }
        var seen = Set(entries.compactMap(\.item.videoId))
        for entry in newer.upcoming where entry.item.videoId.map({ seen.insert($0).inserted }) ?? false {
            page.entries.append(QueueEntry(item: entry.item, isCurrent: false, index: page.entries.count))
        }
        return page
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

/// An album or playlist page: its header and tracks, then any shelves under them.
public struct CollectionPage: Hashable, Sendable {
    public var kind: ItemKind
    public var title: String
    /// "Album • 2000", "Playlist • 2026".
    public var subtitle: String
    public var artist: String
    public var artistId: String?
    /// "10 songs • 42 minutes".
    public var detail: String
    public var thumbnail: URL?
    public var playlistId: String?
    public var tracks: [MediaItem]
    public var more: [Shelf]
    /// More tracks to fetch (`CatalogParser.moreTracks`); nil when all are here.
    public var continuation: String?
    /// Its tracks took the album's own recordings (`takeRecordings`). Playing `playlistId` would
    /// bring the music videos back, so these play as a list from the phone.
    public var playsOwnTracks = false

    public init(
        kind: ItemKind, title: String, subtitle: String = "", artist: String = "", artistId: String? = nil,
        detail: String = "", thumbnail: URL? = nil, playlistId: String? = nil, tracks: [MediaItem] = [], more: [Shelf] = []
    ) {
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.artist = artist
        self.artistId = artistId
        self.detail = detail
        self.thumbnail = thumbnail
        self.playlistId = playlistId
        self.tracks = tracks
        self.more = more
    }
}

/// An artist page: header, shuffle and mix, then its shelves (top songs first).
public struct ArtistPage: Hashable, Sendable {
    public var name: String
    public var thumbnail: URL?
    /// "28.7M monthly audience" and similar.
    public var detail: String
    /// Plays the artist's songs shuffled, and the artist's mix (radio).
    public var shuffle: MediaItem?
    public var radio: MediaItem?
    /// The full top-songs list, as a playlist page.
    public var songsBrowseId: String?
    public var shelves: [Shelf]
    /// The artist's bio from YouTube Music (empty when it has none).
    public var about = ""

    public init(
        name: String, thumbnail: URL? = nil, detail: String = "", shuffle: MediaItem? = nil, radio: MediaItem? = nil,
        songsBrowseId: String? = nil, shelves: [Shelf] = []
    ) {
        self.name = name
        self.thumbnail = thumbnail
        self.detail = detail
        self.shuffle = shuffle
        self.radio = radio
        self.songsBrowseId = songsBrowseId
        self.shelves = shelves
    }
}

/// A song's lyrics as YouTube Music shows them (plain text) and where they come from.
public struct Lyrics: Hashable, Sendable {
    public var text: String
    public var source: String

    public init(text: String, source: String) {
        self.text = text
        self.source = source
    }
}

/// What YouTube Music suggests while typing: searches to run and items to open.
public struct SearchSuggestions: Hashable, Sendable {
    public var queries: [String]
    public var items: [MediaItem]

    public init(queries: [String] = [], items: [MediaItem] = []) {
        self.queries = queries
        self.items = items
    }
}

extension MediaItem {
    /// Find in a list: every word of `query` appears in the title, artist or album, ignoring
    /// case and accents ("beyonce halo" finds "Halo" by "Beyoncé"). An empty query matches.
    public func matches(_ query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let text = [title, artist, album, subtitle].joined(separator: " ")
        return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
