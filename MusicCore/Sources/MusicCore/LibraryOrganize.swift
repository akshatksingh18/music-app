import Foundation

/// Sorting Library's one list of everything.
public enum LibraryOrder: String, CaseIterable, Sendable {
    case recents = "Recents", name = "Name", creator = "Creator"

    /// Pinned lists (`pinned`, by ID) come first; `rank` is each ID's place among the last played.
    /// By creator, your own playlists come before the rest and an artist is their own creator.
    public func sorted(_ items: [MediaItem], pinned: Set<String>, rank: [String: Int]) -> [MediaItem] {
        func before(_ a: String, _ b: String) -> Bool { a.localizedStandardCompare(b) == .orderedAscending }
        func creator(_ item: MediaItem) -> String {
            if item.browseId?.hasPrefix("phone:") == true { return "" }
            return item.kind == .artist ? item.title : AlbumOrder.artist(of: item)
        }
        return items.sorted { a, b in
            let first = a.browseId ?? a.id, second = b.browseId ?? b.id
            if pinned.contains(first) != pinned.contains(second) { return pinned.contains(first) }
            switch self {
            case .recents: return (rank[first] ?? .max) < (rank[second] ?? .max)
            case .name: return before(a.title, b.title)
            case .creator:
                let one = creator(a), two = creator(b)
                return one == two ? before(a.title, b.title) : before(one, two)
            }
        }
    }
}

/// Sorting saved albums in Library.
public enum AlbumOrder: String, CaseIterable, Sendable {
    case saved = "Recently saved", title = "Title", artist = "Artist"

    public func sorted(_ albums: [MediaItem]) -> [MediaItem] {
        func before(_ a: String, _ b: String) -> Bool { a.localizedStandardCompare(b) == .orderedAscending }
        switch self {
        case .saved:
            return albums
        case .title:
            return albums.sorted { before($0.title, $1.title) }
        case .artist:
            return albums.sorted { first, second in
                let a = Self.artist(of: first), b = Self.artist(of: second)
                return a == b ? before(first.title, second.title) : before(a, b)
            }
        }
    }

    /// An album's artist: its own field, else the first part of its subtitle ("Album • Artist • 2024").
    static func artist(of album: MediaItem) -> String {
        if !album.artist.isEmpty { return album.artist }
        let parts = album.subtitle.components(separatedBy: " • ").filter { !["Album", "EP", "Single", "Playlist"].contains($0) }
        return parts.first ?? album.subtitle
    }
}

/// What a search of the phone's library found.
public struct LibrarySearchResults: Equatable, Sendable {
    /// Songs: liked, in phone playlists, downloaded, then played lately; each once.
    public var songs: [MediaItem] = []
    /// Phone playlists whose name, folder or description matches.
    public var playlists: [LocalPlaylist] = []
    /// Smart playlists whose name matches.
    public var smartPlaylists: [SmartPlaylist] = []
    /// Albums and playlists saved or pinned, and artists followed.
    public var lists: [MediaItem] = []

    public var isEmpty: Bool { songs.isEmpty && playlists.isEmpty && smartPlaylists.isEmpty && lists.isEmpty }
}

extension LocalLibrary {
    /// At most this many pins at the top of Library, as Spotify allows.
    public static let pinLimit = 20

    // MARK: Folders

    /// Folder names in use, A to Z.
    public var folders: [String] {
        Set(playlists.compactMap(\.folder)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Puts a playlist in a folder (a new name makes the folder), or takes it out (nil or blank).
    public mutating func move(playlist id: UUID, toFolder folder: String?) {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return }
        let name = folder?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        playlists[index].folder = name.isEmpty ? nil : name
    }

    /// Renames a folder; a name already in use merges the two.
    public mutating func renameFolder(_ old: String, to new: String) {
        let name = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        for index in playlists.indices where playlists[index].folder == old { playlists[index].folder = name }
    }

    /// A folder's songs as one list (Spotify plays a folder whole): its playlists in your order,
    /// each song once, leaving out playlists that keep their plays private.
    public func songs(inFolder name: String) -> [MediaItem] {
        var seen = Set<String>()
        return orderedPlaylists(by: .custom)
            .filter { $0.folder == name && !$0.playsPrivate }
            .flatMap { $0.items }
            .filter { item in item.isTrack && (item.videoId.map { seen.insert($0).inserted } ?? false) }
    }

    /// Removes a folder; its playlists stay, out of any folder.
    public mutating func removeFolder(_ name: String) {
        for index in playlists.indices where playlists[index].folder == name { playlists[index].folder = nil }
    }

    // MARK: Pins

    public func isPinned(_ item: MediaItem) -> Bool {
        let key = Self.listKey(item)
        return pins.contains { Self.listKey($0) == key }
    }

    /// Room for another pin.
    public var canPin: Bool { pins.count < Self.pinLimit }

    /// Pins an album, playlist or artist at the top of Library, or unpins it. Songs are not
    /// pinned, nor one past the limit.
    public mutating func togglePinned(_ item: MediaItem) {
        let key = Self.listKey(item)
        if let index = pins.firstIndex(where: { Self.listKey($0) == key }) {
            pins.remove(at: index)
        } else if !item.isTrack, canPin {
            pins.append(item)
        }
    }

    /// Reorders the pins (Edit pins), as a list's drag does.
    public mutating func movePins(from source: IndexSet, to destination: Int) {
        pins.reorder(from: source, to: destination)
    }

    /// Unpins the pins at `offsets` (Edit pins).
    public mutating func unpin(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where pins.indices.contains(index) { pins.remove(at: index) }
    }

    // MARK: Search

    /// Everything on the phone matching `query` (title, artist, album or name). Hidden songs
    /// are left out; `downloads` are the saved songs, searched after the phone's lists. With
    /// `allowingTypos`, a query that finds nothing is tried again a typing mistake away.
    public func search(_ query: String, downloads: [MediaItem] = [], songLimit: Int = 50,
                       allowingTypos: Bool = true) -> LibrarySearchResults {
        let words = SearchWords(query)
        guard !words.isEmpty else { return LibrarySearchResults() }
        let exact = search(words, close: false, downloads: downloads, songLimit: songLimit)
        return exact.isEmpty && allowingTypos ? search(words, close: true, downloads: downloads, songLimit: songLimit) : exact
    }

    private func search(_ words: SearchWords, close: Bool, downloads: [MediaItem], songLimit: Int) -> LibrarySearchResults {
        func matches(_ fields: String...) -> Bool { words.match(fields, close: close) }
        var results = LibrarySearchResults()

        var seenSongs = Set<String>()
        let songs = liked + playlists.flatMap(\.items) + downloads + history.map(\.item)
        for item in playable(songs) {
            guard results.songs.count < songLimit else { break }
            guard let id = item.videoId, !seenSongs.contains(id),
                  words.match(item, close: close) else { continue }
            seenSongs.insert(id)
            results.songs.append(item)
        }

        results.playlists = orderedPlaylists.filter { matches($0.name, $0.folder ?? "", $0.about ?? "") }
        results.smartPlaylists = smartPlaylists.filter { matches($0.name) }

        var seenLists = Set<String>()
        for item in pins + saved + followed {
            let key = Self.listKey(item)
            guard !seenLists.contains(key), matches(item.title, item.subtitle, item.artist) else { continue }
            seenLists.insert(key)
            results.lists.append(item)
        }
        return results
    }
}

extension Array {
    /// Moves the elements at `source` as a list's drag does.
    mutating func reorder(from source: IndexSet, to destination: Int) {
        let picked = source.filter { indices.contains($0) }.sorted()
        let moving = picked.map { self[$0] }
        let above = picked.filter { $0 < destination }.count
        for index in picked.reversed() { remove(at: index) }
        insert(contentsOf: moving, at: Swift.min(Swift.max(0, destination - above), count))
    }
}
