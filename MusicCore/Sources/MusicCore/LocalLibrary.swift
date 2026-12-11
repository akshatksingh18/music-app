import Foundation

/// A playlist kept on the phone.
public struct LocalPlaylist: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var items: [MediaItem]
    public var updated: Date
    /// Kept at the top of Library.
    public var pinned = false
    /// Akshat's own cover photo (a small JPEG), in place of the four artworks.
    public var cover: Data?

    public init(id: UUID = UUID(), name: String, items: [MediaItem] = [], updated: Date, pinned: Bool = false) {
        self.id = id
        self.name = name
        self.items = items
        self.updated = updated
        self.pinned = pinned
    }

    /// Reads files saved before a field existed (a missing field takes its default).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        items = try container.decodeIfPresent([MediaItem].self, forKey: .items) ?? []
        updated = try container.decodeIfPresent(Date.self, forKey: .updated) ?? Date(timeIntervalSince1970: 0)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        cover = try container.decodeIfPresent(Data.self, forKey: .cover)
    }
}

/// One play of a song, for history and the most-played artists.
public struct Play: Codable, Hashable, Sendable {
    public var item: MediaItem
    public var at: Date

    public init(item: MediaItem, at: Date) {
        self.item = item
        self.at = at
    }
}

public struct ArtistPlays: Hashable, Sendable, Identifiable {
    public var name: String
    public var plays: Int
    /// A recent song by the artist, for its artwork.
    public var sample: MediaItem

    public var id: String { name }
}

/// When a song counts as played: 30 seconds in, as Spotify counts a stream, or half of a song
/// shorter than a minute. Skipped songs stay out of history, stats and mixes.
public enum ListenRule {
    public static let seconds: TimeInterval = 30

    public static func threshold(duration: TimeInterval) -> TimeInterval {
        duration > 0 ? min(seconds, duration / 2) : seconds
    }

    public static func counts(position: TimeInterval, duration: TimeInterval) -> Bool {
        position >= threshold(duration: duration)
    }
}

/// Likes, playlists, history and recent searches, kept only on the phone (no account sync).
public struct LocalLibrary: Codable, Equatable, Sendable {
    public static let historyDays = 90
    public static let historyLimit = 5000
    public static let searchLimit = 10
    /// A song reported again within this many seconds is the same play.
    public static let repeatWindow: TimeInterval = 60

    /// Newest first.
    public var liked: [MediaItem] = []
    public var playlists: [LocalPlaylist] = []
    /// Newest first.
    public var history: [Play] = []
    public var recentSearches: [String] = []
    /// Songs never to play: skipped whenever they start, left out of lists from the phone.
    public var hidden: [MediaItem] = []
    /// Artists never to play (Don't play this artist): their songs are treated as hidden. Each is
    /// an artist item: the name as `title`, the page as `browseId` when known.
    public var hiddenArtists: [MediaItem] = []
    /// Artists followed in the app (their YouTube Music pages), newest first.
    public var followed: [MediaItem] = []
    /// Albums and playlists from YouTube Music saved to Library on the phone, newest first.
    public var saved: [MediaItem] = []
    /// Lists played lately (albums, playlists, artist mixes, phone playlists, liked songs),
    /// newest first, for Home's Jump back in.
    public var recentLists: [MediaItem] = []
    /// Months of listening older than the history, newest first (`ListeningMonths.swift`).
    public var months: [MonthSummary] = []
    /// Months from a Spotify listening-history import (`SpotifyHistory`), kept apart from the
    /// app's own so a second import replaces rather than adds.
    public var spotifyMonths: [MonthSummary] = []

    public static let recentListLimit = 12
    /// `browseId` of the entries in `recentLists` that stand for lists on the phone.
    public static let likedListId = "phone:liked"
    public static func phoneListId(_ id: UUID) -> String { "phone:" + id.uuidString }

    public init() {}

    /// Reads files saved before a field existed (a missing field takes its default), so a new
    /// field never costs the saved library.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        liked = try container.decodeIfPresent([MediaItem].self, forKey: .liked) ?? []
        playlists = try container.decodeIfPresent([LocalPlaylist].self, forKey: .playlists) ?? []
        history = try container.decodeIfPresent([Play].self, forKey: .history) ?? []
        recentSearches = try container.decodeIfPresent([String].self, forKey: .recentSearches) ?? []
        hidden = try container.decodeIfPresent([MediaItem].self, forKey: .hidden) ?? []
        hiddenArtists = try container.decodeIfPresent([MediaItem].self, forKey: .hiddenArtists) ?? []
        followed = try container.decodeIfPresent([MediaItem].self, forKey: .followed) ?? []
        saved = try container.decodeIfPresent([MediaItem].self, forKey: .saved) ?? []
        recentLists = try container.decodeIfPresent([MediaItem].self, forKey: .recentLists) ?? []
        months = try container.decodeIfPresent([MonthSummary].self, forKey: .months) ?? []
        spotifyMonths = try container.decodeIfPresent([MonthSummary].self, forKey: .spotifyMonths) ?? []
    }

    private static func listKey(_ item: MediaItem) -> String {
        item.browseId ?? item.playlistId ?? "\(item.kind.rawValue)|\(item.title)"
    }

    public func isSaved(_ item: MediaItem) -> Bool {
        let key = Self.listKey(item)
        return saved.contains { Self.listKey($0) == key }
    }

    /// Saves or removes an album or playlist; returns whether it is now saved.
    @discardableResult
    public mutating func toggleSaved(_ item: MediaItem) -> Bool {
        let key = Self.listKey(item)
        if let index = saved.firstIndex(where: { Self.listKey($0) == key }) {
            saved.remove(at: index)
            return false
        }
        saved.insert(item, at: 0)
        return true
    }

    /// Notes a list that started playing, newest first, each once.
    public mutating func noteList(_ item: MediaItem) {
        let key = Self.listKey(item)
        recentLists.removeAll { Self.listKey($0) == key }
        recentLists.insert(item, at: 0)
        if recentLists.count > Self.recentListLimit { recentLists.removeLast(recentLists.count - Self.recentListLimit) }
    }

    /// Lists played lately that still exist (a deleted phone playlist drops out).
    public var jumpBackIn: [MediaItem] {
        recentLists.filter { item in
            guard let id = item.browseId, id.hasPrefix("phone:"), id != Self.likedListId else { return true }
            return playlists.contains { Self.phoneListId($0.id) == id }
        }
    }

    /// Songs on the phone (liked, playlists, history) whose title, artist or album matches,
    /// liked ones first, each once.
    public func songs(matching query: String, limit: Int = 5) -> [MediaItem] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        var seen = Set<String>()
        var found: [MediaItem] = []
        let all = liked + playlists.flatMap(\.items) + history.map(\.item)
        for item in all {
            guard let id = item.videoId, !seen.contains(id) else { continue }
            guard item.title.localizedCaseInsensitiveContains(text) || item.artist.localizedCaseInsensitiveContains(text)
                || item.album.localizedCaseInsensitiveContains(text) else { continue }
            seen.insert(id)
            found.append(item)
            if found.count == limit { break }
        }
        return found
    }

    /// Phone playlists whose name matches.
    public func playlists(matching query: String) -> [LocalPlaylist] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }
        return orderedPlaylists.filter { $0.name.localizedCaseInsensitiveContains(text) }
    }

    public func isFollowing(_ browseId: String?) -> Bool {
        guard let browseId else { return false }
        return followed.contains { $0.browseId == browseId }
    }

    /// Follows or unfollows an artist page; returns whether it is now followed.
    @discardableResult
    public mutating func toggleFollow(_ artist: MediaItem) -> Bool {
        guard let browseId = artist.browseId else { return false }
        if let index = followed.firstIndex(where: { $0.browseId == browseId }) {
            followed.remove(at: index)
            return false
        }
        var entry = artist
        entry.kind = .artist
        followed.insert(entry, at: 0)
        return true
    }

    /// Removes plays from history (offsets into `history`).
    public mutating func removePlays(at offsets: IndexSet) {
        history = history.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    }

    public mutating func clearHistory() {
        history.removeAll()
        months.removeAll()
        spotifyMonths.removeAll()
    }

    /// Playlists for Library: pinned ones first, each group in its saved order.
    public var orderedPlaylists: [LocalPlaylist] {
        playlists.filter(\.pinned) + playlists.filter { !$0.pinned }
    }

    public mutating func togglePin(_ id: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].pinned.toggle()
    }

    /// A copy of a playlist named "<name> copy", placed after it; its id.
    @discardableResult
    public mutating func duplicatePlaylist(_ id: UUID, at date: Date) -> UUID? {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return nil }
        let copy = LocalPlaylist(name: playlists[index].name + " copy", items: playlists[index].items, updated: date)
        playlists.insert(copy, at: index + 1)
        return copy.id
    }

    public func isLiked(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return liked.contains { $0.videoId == videoId }
    }

    /// Likes or unlikes a song; returns whether it is now liked.
    @discardableResult
    public mutating func toggleLike(_ item: MediaItem) -> Bool {
        guard let videoId = item.videoId else { return false }
        if let index = liked.firstIndex(where: { $0.videoId == videoId }) {
            liked.remove(at: index)
            return false
        }
        liked.insert(item, at: 0)
        return true
    }

    /// Adds songs to liked songs (newest first, in the order given) unless already there; returns
    /// how many were added.
    @discardableResult
    public mutating func like(_ items: [MediaItem]) -> Int {
        var known = Set(liked.compactMap(\.videoId))
        let fresh = items.filter { item in item.videoId.map { known.insert($0).inserted } ?? false }
        liked.insert(contentsOf: fresh, at: 0)
        return fresh.count
    }

    /// Records a play unless it repeats the newest one; keeps 90 days and at most 5,000 plays.
    public mutating func recordPlay(_ item: MediaItem, at date: Date) {
        guard item.videoId != nil else { return }
        if let newest = history.first, newest.item.videoId == item.videoId,
           date.timeIntervalSince(newest.at) < Self.repeatWindow { return }
        history.insert(Play(item: item, at: date), at: 0)
        let cutoff = date.addingTimeInterval(-Double(Self.historyDays) * 86_400)
        archive(history.filter { $0.at < cutoff })
        history.removeAll { $0.at < cutoff }
        if history.count > Self.historyLimit {
            archive(Array(history.suffix(history.count - Self.historyLimit)))
            history.removeLast(history.count - Self.historyLimit)
        }
    }

    /// The artists played most, most first; ties go to the one played more recently.
    public func topArtists(limit: Int) -> [ArtistPlays] {
        var order: [String] = []
        var counts: [String: (Int, MediaItem)] = [:]
        for play in history {
            let name = play.item.artist.trimmingCharacters(in: .whitespaces)
            guard !name.isEmpty else { continue }
            if let existing = counts[name] {
                counts[name] = (existing.0 + 1, existing.1)
            } else {
                counts[name] = (1, play.item)
                order.append(name)
            }
        }
        return order.enumerated()
            .sorted { counts[$0.element]!.0 != counts[$1.element]!.0 ? counts[$0.element]!.0 > counts[$1.element]!.0 : $0.offset < $1.offset }
            .prefix(limit)
            .map { ArtistPlays(name: $0.element, plays: counts[$0.element]!.0, sample: counts[$0.element]!.1) }
    }

    public mutating func recordSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        recentSearches.insert(trimmed, at: 0)
        if recentSearches.count > Self.searchLimit { recentSearches.removeLast(recentSearches.count - Self.searchLimit) }
    }

    @discardableResult
    public mutating func createPlaylist(named name: String, at date: Date) -> UUID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let playlist = LocalPlaylist(name: trimmed.isEmpty ? "New playlist" : trimmed, updated: date)
        playlists.insert(playlist, at: 0)
        return playlist.id
    }

    /// A new playlist holding `items` (each song once, in order).
    @discardableResult
    public mutating func createPlaylist(named name: String, items: [MediaItem], at date: Date) -> UUID {
        let id = createPlaylist(named: name, at: date)
        var seen = Set<String>()
        playlists[0].items = items.filter { item in item.videoId.map { seen.insert($0).inserted } ?? false }
        return id
    }

    /// Adds a song to a playlist unless it is already there.
    public mutating func add(_ item: MediaItem, toPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }), item.videoId != nil,
              !playlists[index].items.contains(where: { $0.videoId == item.videoId }) else { return }
        playlists[index].items.append(item)
        playlists[index].updated = date
    }

    public func playlist(_ id: UUID, contains videoId: String?) -> Bool {
        guard let videoId else { return false }
        return playlists.first { $0.id == id }?.items.contains { $0.videoId == videoId } ?? false
    }

    /// Takes a song out of a playlist (the add menu's checkmark tapped again).
    public mutating func remove(_ videoId: String, fromPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let before = playlists[index].items.count
        playlists[index].items.removeAll { $0.videoId == videoId }
        if playlists[index].items.count != before { playlists[index].updated = date }
    }

    public mutating func removeItems(at offsets: IndexSet, fromPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].items = playlists[index].items.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
        playlists[index].updated = date
    }

    public mutating func renamePlaylist(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].name = trimmed
    }

    public mutating func deletePlaylist(_ id: UUID) {
        playlists.removeAll { $0.id == id }
    }
}

/// What plays after the current song, ahead of the page's own queue: songs Akshat queued,
/// then the rest of a list from the phone (liked songs, a local playlist) that is playing.
public struct UpNext: Codable, Equatable, Sendable {
    /// "Play next" and "Add to queue", in order.
    public private(set) var queued: [MediaItem] = []
    /// The rest of the phone list playing, and its name.
    public private(set) var context: [MediaItem] = []
    public private(set) var contextName: String?
    /// The whole phone list as it started (for Repeat all), in play order.
    public private(set) var fullContext: [MediaItem] = []
    /// Songs played before the current one while a phone list plays, oldest first (for Previous).
    public private(set) var previous: [MediaItem] = []
    /// The song playing, as last reported.
    public private(set) var playing: MediaItem?
    /// Songs smart shuffle mixed into the phone list (optional, so queues saved before it read).
    var suggestedIds: Set<String>?

    public static let previousLimit = 50

    public init() {}

    /// Whether a list from the phone is playing (the app, not the page, steps through it).
    public var isPhoneList: Bool { contextName != nil }

    /// The song to play instead of the page's next one, if any.
    public var next: MediaItem? { queued.first ?? context.first }

    public mutating func playNext(_ item: MediaItem) { queued.insert(item, at: 0) }
    public mutating func add(_ item: MediaItem) { queued.append(item) }

    /// The most songs queued at once (a long playlist added to the queue stops there).
    public static let queueLimit = 500

    /// A whole album or playlist after the song playing, in its order. Returns how many went in.
    @discardableResult
    public mutating func playNext(_ items: [MediaItem]) -> Int {
        let songs = Array(items.filter { $0.videoId != nil }.prefix(max(Self.queueLimit - queued.count, 0)))
        queued.insert(contentsOf: songs, at: 0)
        return songs.count
    }

    /// A whole album or playlist at the end of the queue. Returns how many went in.
    @discardableResult
    public mutating func add(_ items: [MediaItem]) -> Int {
        let songs = Array(items.filter { $0.videoId != nil }.prefix(max(Self.queueLimit - queued.count, 0)))
        queued += songs
        return songs.count
    }

    public mutating func removeQueued(at offsets: IndexSet) {
        queued = queued.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    }

    public mutating func moveQueued(from source: IndexSet, to destination: Int) {
        let moving = source.sorted().map { queued[$0] }
        var rest = queued.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let before = source.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: min(max(destination - before, 0), rest.count))
        queued = rest
    }

    public mutating func clearQueued() { queued = [] }

    /// Starts a phone list: the songs after the one starting now play next.
    public mutating func startContext(_ items: [MediaItem], name: String, first: MediaItem? = nil) {
        suggestedIds = nil
        context = items
        contextName = name
        fullContext = (first.map { [$0] } ?? []) + items
        previous = []
        playing = nil
    }

    /// A page list (album, playlist, radio) took over: the phone list stops.
    public mutating func endContext() {
        context = []
        contextName = nil
        fullContext = []
        previous = []
    }

    /// A song started: the one before it goes on the Previous stack.
    public mutating func nowPlaying(_ item: MediaItem) {
        guard item.videoId != playing?.videoId else { return }
        if let playing, isPhoneList {
            previous.append(playing)
            if previous.count > Self.previousLimit { previous.removeFirst(previous.count - Self.previousLimit) }
        }
        playing = item
    }

    /// Previous in a phone list: the song before, with the current one put back at the front of
    /// the list so Next returns to it. Nil when there is nothing before.
    public mutating func stepBack() -> MediaItem? {
        guard isPhoneList, let before = previous.popLast() else { return nil }
        if let playing { context.insert(playing, at: 0) }
        playing = nil
        return before
    }

    /// Shuffles the rest of the phone list (Shuffle while one plays), artists spread apart.
    public mutating func shuffleContext() {
        context = SpreadShuffle.shuffled(context)
    }

    /// The rest of the phone list, rearranged (smart shuffle's suggestions mixed in).
    mutating func replaceContext(_ items: [MediaItem]) { context = items }

    /// Repeat all: when the phone list has run out, it starts again from its first song.
    /// Returns whether it refilled.
    @discardableResult
    public mutating func loopIfFinished() -> Bool {
        guard isPhoneList, context.isEmpty, !fullContext.isEmpty else { return false }
        context = fullContext
        return true
    }

    /// After a relaunch, Resume brings back the saved phone list and queue when the song it
    /// resumes is the one that was playing. Returns whether it did.
    @discardableResult
    public mutating func restore(_ saved: UpNext, resuming videoId: String) -> Bool {
        guard saved.playing?.videoId == videoId else { return false }
        self = saved
        return true
    }

    /// The page started `videoId` in place of its own next song: drops it from the front.
    public mutating func started(_ videoId: String) {
        if queued.first?.videoId == videoId {
            queued.removeFirst()
        } else if context.first?.videoId == videoId {
            context.removeFirst()
        }
    }
}
