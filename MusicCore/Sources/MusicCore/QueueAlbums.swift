import Foundation

/// Whole albums in the queue (Doppler 3's queue grouping): an album's queued songs kept
/// together, or taken out together.
extension UpNext {
    /// The album a song is from: its album's name with its main artist (so songs with and
    /// without an album page match), else its album page; nil when it has neither (a video, or
    /// a song from a radio without an album).
    public static func albumKey(of item: MediaItem) -> String? {
        let album = item.album.trimmingCharacters(in: .whitespaces)
        if !album.isEmpty { return album.lowercased() + "|" + LocalLibrary.mainArtist(of: item).lowercased() }
        if let albumId = item.albumId, !albumId.isEmpty { return albumId }
        return nil
    }

    /// How many queued songs are from the same album as `item`.
    public func queuedCount(fromAlbumOf item: MediaItem) -> Int {
        guard let key = Self.albumKey(of: item) else { return 0 }
        return queued.filter { Self.albumKey(of: $0) == key }.count
    }

    /// Takes every queued song from `item`'s album out of the queue; returns how many.
    @discardableResult
    public mutating func removeQueued(fromAlbumOf item: MediaItem) -> Int {
        guard let key = Self.albumKey(of: item) else { return 0 }
        let before = queued.count
        queued.removeAll { Self.albumKey(of: $0) == key }
        return before - queued.count
    }

    /// Each album's songs moved up to its first one, in their order; songs without an album
    /// keep their places among the groups.
    func albumsTogether(_ items: [MediaItem]) -> [MediaItem] {
        var groups: [[MediaItem]] = []
        var groupOfKey: [String: Int] = [:]
        for item in items {
            if let key = Self.albumKey(of: item), let index = groupOfKey[key] {
                groups[index].append(item)
            } else {
                if let key = Self.albumKey(of: item) { groupOfKey[key] = groups.count }
                groups.append([item])
            }
        }
        return groups.flatMap { $0 }
    }
}
