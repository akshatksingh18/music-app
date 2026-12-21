import Foundation

/// Phone lists downloaded whole (Liked songs, phone playlists), as in Spotify: songs added to
/// them later download too. Each list keeps the songs it had when last compared, so only songs
/// added since are new; a song whose download was removed by hand stays removed, and a song
/// taken out of the list and added back counts as added.
public struct DownloadedLists: Codable, Equatable, Sendable {
    /// List ID → the songs (video IDs) it had when last compared.
    public private(set) var known: [String: Set<String>] = [:]

    /// Ordered snapshots, separate from the live list IDs used for automatic downloads.
    public private(set) var collections: [OfflineGroup] = []

    public mutating func remember(_ group: OfflineGroup) {
        guard !group.ids.isEmpty else { return }
        // A partial page cannot replace a known track list for the same download.
        if !group.completeList, collections.contains(where: { $0.id == group.id && $0.completeList }) { return }
        collections.removeAll { $0.id == group.id }
        collections.insert(group, at: 0)
    }

    public init() {}

    private enum CodingKeys: String, CodingKey { case known, collections }

    /// Read list by list: a damaged list drops alone (its songs download again when it is
    /// downloaded again); the others keep their songs.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        collections = container.lossyArray(of: OfflineGroup.self, forKey: .collections)
        guard let lists = try? container.nestedContainer(keyedBy: ListKey.self, forKey: .known) else { return }
        for key in lists.allKeys {
            if let songs = try? lists.decode(Set<String>.self, forKey: key) { known[key.stringValue] = songs }
        }
    }

    /// The saved lists read late (launch read none) with any kept since; a list in both keeps
    /// the saved songs, so songs added meanwhile still download.
    public func recovered(_ saved: DownloadedLists) -> DownloadedLists {
        var result = saved
        for (listId, songs) in known where result.known[listId] == nil { result.known[listId] = songs }
        for group in collections.reversed() { result.remember(group) }
        return result
    }

    private struct ListKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    public var listIds: [String] { known.keys.sorted() }

    public func contains(_ listId: String?) -> Bool {
        guard let listId else { return false }
        return known[listId] != nil
    }

    /// Download pressed on a whole list: its songs now are the known ones.
    public mutating func keep(_ listId: String, songs: [String]) {
        known[listId] = Set(songs)
    }

    /// Cancel or Remove downloads on the list: later songs no longer download.
    /// Returns whether it was kept.
    @discardableResult
    public mutating func drop(_ listId: String) -> Bool {
        known.removeValue(forKey: listId) != nil
    }

    public mutating func removeAll() {
        known = [:]
        collections = []
    }

    /// The songs added to a kept list since it was last compared; the list's songs now become
    /// the known ones. Empty for a list not kept.
    public mutating func added(to listId: String, now songs: [String]) -> Set<String> {
        guard let previous = known[listId] else { return [] }
        let current = Set(songs)
        guard current != previous else { return [] }
        known[listId] = current
        return current.subtracting(previous)
    }

    /// Compares every kept list with its songs now (`songs` gives nil for a list that no longer
    /// exists, which is forgotten). Returns the songs to download, in the lists' order, without
    /// repeats, and whether anything changed (to save).
    public mutating func sync(songs: (String) -> [String]?) -> (toDownload: [String], changed: Bool) {
        var toDownload: [String] = []
        var seen: Set<String> = []
        var changed = false
        for listId in listIds {
            guard let current = songs(listId) else {
                drop(listId)
                changed = true
                continue
            }
            let before = known[listId]
            let new = added(to: listId, now: current)
            if known[listId] != before { changed = true }
            for videoId in current where new.contains(videoId) && seen.insert(videoId).inserted {
                toDownload.append(videoId)
            }
        }
        return (toDownload, changed)
    }
}
