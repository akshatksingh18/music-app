import Foundation

/// Tidying and sharing a phone list (liked songs or a playlist).
extension LocalLibrary {
    /// Later copies in a list: the same song, or the same title by the same main artist under
    /// another ID (a Spotify import can match two versions), ignoring case and accents. The
    /// first copy stays.
    public static func duplicateOffsets(_ items: [MediaItem]) -> IndexSet {
        var seenIds = Set<String>()
        var seenSongs = Set<String>()
        var offsets = IndexSet()
        for (offset, item) in items.enumerated() {
            let song = normalized(item.title) + "\u{1}" + normalized(mainArtist(of: item))
            let isCopy = (item.videoId.map { seenIds.contains($0) } ?? false) || (!item.title.isEmpty && seenSongs.contains(song))
            if isCopy { offsets.insert(offset) }
            if let id = item.videoId { seenIds.insert(id) }
            if !item.title.isEmpty { seenSongs.insert(song) }
        }
        return offsets
    }

    /// A list as text to share: its name and song count, then "1. Title – Artist" lines, each
    /// song's note (if any) indented under it.
    public static func shareText(name: String, about: String? = nil, items: [MediaItem],
                                 notes: [String: String] = [:]) -> String {
        let songs = items.filter(\.isTrack)
        let lines = songs.enumerated().map { index, item in
            let artist = item.artist.isEmpty ? mainArtist(of: item) : item.artist
            let note = item.videoId.flatMap { notes[$0] }.map { "\n   " + $0 } ?? ""
            return "\(index + 1). \(item.title)" + (artist.isEmpty ? "" : " – \(artist)") + note
        }
        let heading = [name + " (\(songs.count) song\(songs.count == 1 ? "" : "s"))"] + (about.map { [$0] } ?? [])
        return (heading + lines).joined(separator: "\n")
    }
}

/// How Library sorts the phone playlists (pinned ones stay first).
public enum PlaylistOrder: String, CaseIterable, Sendable {
    case custom = "Your order", played = "Recently played", updated = "Recently changed", name = "Name"
}

extension LocalLibrary {
    /// The phone playlists, pinned first, each part in `order`.
    public func orderedPlaylists(by order: PlaylistOrder) -> [LocalPlaylist] {
        let sorted: [LocalPlaylist]
        switch order {
        case .custom:
            sorted = playlists
        case .played:
            // By place in Jump back in's recent lists; never played ones after, in their order.
            let rank = Dictionary(recentLists.enumerated().compactMap { index, item in item.browseId.map { ($0, index) } },
                                  uniquingKeysWith: { first, _ in first })
            sorted = playlists.enumerated().sorted { a, b in
                let ra = rank[Self.phoneListId(a.element.id)] ?? Int.max, rb = rank[Self.phoneListId(b.element.id)] ?? Int.max
                return ra != rb ? ra < rb : a.offset < b.offset
            }.map { $0.element }
        case .updated:
            sorted = playlists.sorted { $0.updated > $1.updated }
        case .name:
            sorted = playlists.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
        return sorted.filter(\.pinned) + sorted.filter { !$0.pinned }
    }
}

extension LocalLibrary {
    /// The longest description kept.
    public static let aboutLimit = 300

    /// Sets a playlist's description, trimmed and cut to `aboutLimit`; empty removes it.
    public mutating func setAbout(_ text: String, ofPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.aboutLimit))
        playlists[index].about = trimmed.isEmpty ? nil : trimmed
        playlists[index].updated = date
    }

    public static let noteLimit = 200

    /// Sets a song's note in a playlist, trimmed and cut to `noteLimit`; empty removes it. Taking
    /// a song out keeps its note (so Undo brings both back); notes of songs no longer in the
    /// playlist go here instead.
    public mutating func setNote(_ text: String, forSong videoId: String, inPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.noteLimit))
        playlists[index].notes[videoId] = trimmed.isEmpty ? nil : trimmed
        let present = Set(playlists[index].items.compactMap(\.videoId))
        playlists[index].notes = playlists[index].notes.filter { present.contains($0.key) }
        playlists[index].updated = date
    }

    public mutating func setAddsToTop(_ on: Bool, ofPlaylist id: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].addsToTop = on
    }

    public mutating func setPlaysPrivate(_ on: Bool, ofPlaylist id: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].playsPrivate = on
    }

    public mutating func setCollectsLikes(_ on: Bool, ofPlaylist id: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].collectsLikes = on
    }

    /// Moves a playlist's songs at `offsets` to its top or bottom, keeping their order (Spotify's
    /// playlist bulk edit); false when nothing moved.
    @discardableResult
    public mutating func movePicked(_ offsets: IndexSet, inPlaylist id: UUID, toTop: Bool) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return false }
        let items = playlists[index].items
        let picked = items.indices.filter { offsets.contains($0) }.map { items[$0] }
        let rest = items.indices.filter { !offsets.contains($0) }.map { items[$0] }
        let moved = toTop ? picked + rest : rest + picked
        guard !picked.isEmpty, moved.map(\.id) != items.map(\.id) else { return false }
        playlists[index].items = moved
        return true
    }

    /// Adds songs to a playlist and, with `liking` (Apple Music's Add Playlist Songs), likes the
    /// songs not liked yet; how many went in and the newly liked songs (for `collectLikes`).
    @discardableResult
    public mutating func add(_ items: [MediaItem], toPlaylist id: UUID, at date: Date,
                             liking: Bool) -> (added: Int, liked: [MediaItem]) {
        let added = add(items, toPlaylist: id, at: date)
        guard liking, playlists.contains(where: { $0.id == id }) else { return (added, []) }
        var known = Set(liked.compactMap(\.videoId))
        let fresh = items.filter { item in item.isTrack && (item.videoId.map { known.insert($0).inserted } ?? false) }
        like(fresh)
        return (added, fresh)
    }

    /// Adds newly liked songs to each playlist that collects likes (leaving out songs already in
    /// it); the names of the playlists that got any, in Library order.
    @discardableResult
    public mutating func collectLikes(_ items: [MediaItem], at date: Date) -> [String] {
        orderedPlaylists.filter(\.collectsLikes).compactMap { list in
            add(items, toPlaylist: list.id, at: date) > 0 ? list.name : nil
        }
    }

    /// True when `item` plays from the phone list `listId` (`phoneListId`) whose plays are
    /// private and which holds the song; songs after the list (radio, suggestions) still count.
    public func keepsPlayPrivate(_ item: MediaItem, inList listId: String?) -> Bool {
        guard let listId, let videoId = item.videoId,
              let list = playlists.first(where: { Self.phoneListId($0.id) == listId }), list.playsPrivate
        else { return false }
        return list.items.contains { $0.videoId == videoId }
    }

    /// Sets or removes (nil) a phone playlist's own cover photo.
    public mutating func setCover(_ data: Data?, ofPlaylist id: UUID, at date: Date) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        playlists[index].cover = data
        playlists[index].updated = date
    }
}

extension LocalLibrary {
    /// A new playlist of one playlist's songs, then the other's not already in it (Spotify's
    /// Mix playlists): "First + Second", placed after the first, in its folder. Both stay.
    @discardableResult
    public mutating func combinePlaylists(_ first: UUID, with second: UUID, at date: Date) -> UUID? {
        guard first != second, let index = playlists.firstIndex(where: { $0.id == first }),
              let other = playlists.first(where: { $0.id == second }) else { return nil }
        let base = playlists[index]
        var seen = Set(base.items.compactMap(\.videoId))
        let added = other.items.filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
        var combined = LocalPlaylist(name: "\(base.name) + \(other.name)", items: base.items + added, updated: date)
        combined.folder = base.folder
        playlists.insert(combined, at: index + 1)
        return combined.id
    }
}

extension Array where Element == MediaItem {
    /// The songs with every word of the query in their title, artist or album (all of them for
    /// an empty one); when there are none, those a typing mistake away (`SearchWords`).
    public func matching(_ query: String) -> [MediaItem] {
        let words = SearchWords(query)
        guard !words.isEmpty else { return self }
        let exact = filter { words.match($0, close: false) }
        return exact.isEmpty ? filter { words.match($0, close: true) } : exact
    }

    public func sortedByTitle() -> [MediaItem] {
        sorted { Self.order($0.title, $1.title) == .orderedAscending }
    }

    /// By artist, then title.
    public func sortedByArtist() -> [MediaItem] { sortedBy(\.artist) }

    /// By a text field (artist, album), then title.
    public func sortedBy(_ key: KeyPath<MediaItem, String>) -> [MediaItem] {
        sorted {
            let compared = Self.order($0[keyPath: key], $1[keyPath: key])
            return compared == .orderedSame ? Self.order($0.title, $1.title) == .orderedAscending : compared == .orderedAscending
        }
    }

    /// Names in order, whatever marks they open with ('With Or Without You' goes under W).
    private static func order(_ one: String, _ other: String) -> ComparisonResult {
        func plain(_ name: String) -> String {
            let start = name.drop { !$0.isLetter && !$0.isNumber }
            return start.isEmpty ? name : String(start)
        }
        return plain(one).localizedCaseInsensitiveCompare(plain(other))
    }
}

extension Array where Element == MediaItem {
    /// When the song playing and these songs after it end (Pocket Casts' and Plexamp's finish
    /// time): what is left of the song plus their lengths; nil when that adds up to nothing or a song's
    /// length is not known (songs from Home's rows come without one).
    public func endTime(leftOfSong: Double, now: Date) -> Date? {
        guard allSatisfy({ ($0.duration ?? 0) > 0 }) else { return nil }
        let seconds = Swift.max(0, leftOfSong) + reduce(0) { $0 + ($1.duration ?? 0) }
        return seconds > 0 ? now.addingTimeInterval(seconds) : nil
    }

    /// "12 songs • 48 min" (or "1 h 5 min"); "48 min+" when some lengths are not known, and only
    /// the count when none is.
    public var lengthSummary: String {
        let songs = count == 1 ? "1 song" : "\(count) songs"
        let known = compactMap(\.duration).filter { $0 > 0 }
        guard !known.isEmpty else { return songs }
        let seconds = known.reduce(0, +)
        let minutes = Int((seconds / 60).rounded())
        let length = minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
        return "\(songs) • \(length)\(known.count < count ? "+" : "")"
    }
}
