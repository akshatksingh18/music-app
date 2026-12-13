import Foundation

/// One play of a song, for history and the most-played artists.
public struct Play: Codable, Hashable, Sendable {
    public var item: MediaItem
    public var at: Date
    /// What it played from (the player's playing-from: a playlist, album, radio or Liked songs);
    /// nil for plays kept before it was recorded.
    public var from: String?

    public init(item: MediaItem, at: Date, from: String? = nil) {
        self.item = item
        self.at = at
        self.from = from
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
    /// Albums, playlists and artists pinned to the top of Library (`LibraryOrganize.swift`).
    public var pins: [MediaItem] = []
    /// Songs skipped for a while (Snooze), each until its date (`LocalLibrary+Snooze.swift`).
    public var snoozed: [Snooze] = []
    /// Songs never to suggest again (Don't suggest; Spotify's "less of this"), newest first.
    /// They still play when chosen (`LocalLibrary+Hidden.swift`).
    public var unsuggested: [MediaItem] = []
    /// Artists never to suggest (Don't suggest this artist), newest first; they still play.
    public var unsuggestedArtists: [MediaItem] = []
    /// Songs whose plays stay private, newest first (`LocalLibrary+PrivateSongs.swift`).
    public var privateSongs: [MediaItem] = []
    /// Listen later: songs, albums and playlists to get to, oldest first; each leaves once played.
    public var later: [MediaItem] = []
    /// Songs left before they counted as a play, newest first, for 90 days (`Skips.swift`).
    public var skips: [Play] = []
    /// Playlists made from rules (`SmartPlaylist.swift`), in the order made.
    public var smartPlaylists: [SmartPlaylist] = []
    /// Moments in songs kept to play from (`Bookmarks.swift`), newest first.
    public var bookmarks: [Bookmark] = []
    /// Phone playlists deleted lately, newest first, to restore (`LocalLibrary+Deleted.swift`).
    public var deletedPlaylists: [DeletedPlaylist] = []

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
        pins = try container.decodeIfPresent([MediaItem].self, forKey: .pins) ?? []
        snoozed = try container.decodeIfPresent([Snooze].self, forKey: .snoozed) ?? []
        unsuggested = try container.decodeIfPresent([MediaItem].self, forKey: .unsuggested) ?? []
        unsuggestedArtists = try container.decodeIfPresent([MediaItem].self, forKey: .unsuggestedArtists) ?? []
        privateSongs = try container.decodeIfPresent([MediaItem].self, forKey: .privateSongs) ?? []
        later = try container.decodeIfPresent([MediaItem].self, forKey: .later) ?? []
        skips = try container.decodeIfPresent([Play].self, forKey: .skips) ?? []
        smartPlaylists = try container.decodeIfPresent([SmartPlaylist].self, forKey: .smartPlaylists) ?? []
        bookmarks = try container.decodeIfPresent([Bookmark].self, forKey: .bookmarks) ?? []
        deletedPlaylists = try container.decodeIfPresent([DeletedPlaylist].self, forKey: .deletedPlaylists) ?? []
    }

    static func listKey(_ item: MediaItem) -> String {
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
        if !later.isEmpty { later.removeAll { !$0.isTrack && Self.listKey($0) == key } }
        if recentLists.count > Self.recentListLimit { recentLists.removeLast(recentLists.count - Self.recentListLimit) }
    }

    /// Takes a list out of Jump back in (Spotify's Remove from Recents); its place, for Undo.
    @discardableResult
    public mutating func forgetList(_ item: MediaItem) -> Int? {
        let key = Self.listKey(item)
        guard let index = recentLists.firstIndex(where: { Self.listKey($0) == key }) else { return nil }
        recentLists.remove(at: index)
        return index
    }

    /// Puts a forgotten list back at its place (Undo), unless it was played again meanwhile.
    public mutating func restoreList(_ item: MediaItem, at index: Int) {
        let key = Self.listKey(item)
        guard !recentLists.contains(where: { Self.listKey($0) == key }) else { return }
        recentLists.insert(item, at: Swift.min(Swift.max(index, 0), recentLists.count))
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
        skips.removeAll()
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
        var copy = LocalPlaylist(name: playlists[index].name + " copy", items: playlists[index].items, updated: date)
        copy.folder = playlists[index].folder
        copy.about = playlists[index].about
        copy.addsToTop = playlists[index].addsToTop
        copy.playsPrivate = playlists[index].playsPrivate
        copy.notes = playlists[index].notes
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
    public mutating func recordPlay(_ item: MediaItem, at date: Date, from: String? = nil) {
        guard item.videoId != nil else { return }
        if !later.isEmpty { later.removeAll { $0.isTrack && $0.videoId == item.videoId } }
        if let newest = history.first, newest.item.videoId == item.videoId,
           date.timeIntervalSince(newest.at) < Self.repeatWindow { return }
        history.insert(Play(item: item, at: date, from: from), at: 0)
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

    /// Removes one recent search, whatever its case.
    public mutating func forgetSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        recentSearches.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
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
        add([item], toPlaylist: id, at: date)
    }

    /// Adds songs to a playlist, leaving out ones already in it, at its end or (when it adds to
    /// the top) its start, in the order given; returns how many went in.
    @discardableResult
    public mutating func add(_ items: [MediaItem], toPlaylist id: UUID, at date: Date) -> Int {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return 0 }
        var seen = Set(playlists[index].items.compactMap(\.videoId))
        let new = items.filter { item in item.videoId.map { seen.insert($0).inserted } ?? false }
        guard !new.isEmpty else { return 0 }
        if playlists[index].addsToTop {
            playlists[index].items.insert(contentsOf: new, at: 0)
        } else {
            playlists[index].items.append(contentsOf: new)
        }
        playlists[index].updated = date
        return new.count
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

    /// Deletes a phone playlist, keeping it 30 days in Recently deleted.
    public mutating func deletePlaylist(_ id: UUID, at date: Date = Date()) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        keepDeleted(playlists.remove(at: index), at: date)
    }
}
