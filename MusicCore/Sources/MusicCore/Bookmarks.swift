import Foundation

/// A moment in a song kept to come back to (Pocket Casts' bookmarks): the player's menu saves
/// where the song is, and Library → Bookmarks plays it from there.
public struct Bookmark: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var item: MediaItem
    /// Whole seconds into the song.
    public var position: Double
    public var at: Date

    public init(id: UUID = UUID(), item: MediaItem, position: Double, at: Date) {
        self.id = id
        self.item = item
        self.position = position
        self.at = at
    }
}

extension LocalLibrary {
    /// The most bookmarks kept, newest first.
    public static let bookmarkLimit = 200
    /// A bookmark this close (seconds) to one of the same song replaces it.
    static let bookmarkNearby: Double = 5

    /// Keeps a moment of a song; the bookmark, or nil for an item with no video id. One within
    /// five seconds of an existing bookmark of the song replaces it.
    @discardableResult
    public mutating func addBookmark(_ item: MediaItem, at position: Double, now: Date) -> Bookmark? {
        guard let videoId = item.videoId else { return nil }
        let second = max(0, position.rounded(.down))
        bookmarks.removeAll { $0.item.videoId == videoId && abs($0.position - second) < Self.bookmarkNearby }
        let bookmark = Bookmark(item: item, position: second, at: now)
        bookmarks.insert(bookmark, at: 0)
        if bookmarks.count > Self.bookmarkLimit { bookmarks.removeLast(bookmarks.count - Self.bookmarkLimit) }
        return bookmark
    }

    /// A song's bookmarks, earliest moment first.
    public func bookmarks(of videoId: String?) -> [Bookmark] {
        guard let videoId else { return [] }
        return bookmarks.filter { $0.item.videoId == videoId }.sorted { $0.position < $1.position }
    }

    public mutating func deleteBookmark(_ id: UUID) {
        bookmarks.removeAll { $0.id == id }
    }

    /// Puts back a deleted bookmark (Undo) in date order.
    public mutating func restoreBookmark(_ bookmark: Bookmark) {
        guard !bookmarks.contains(where: { $0.id == bookmark.id }) else { return }
        let index = bookmarks.firstIndex { $0.at < bookmark.at } ?? bookmarks.count
        bookmarks.insert(bookmark, at: index)
    }

    /// Adds another library's bookmarks that are missing here, newest first, within the limit.
    mutating func mergeBookmarks(_ other: [Bookmark]) {
        let ids = Set(bookmarks.map(\.id))
        bookmarks += other.filter { !ids.contains($0.id) }
        bookmarks.sort { $0.at > $1.at }
        if bookmarks.count > Self.bookmarkLimit { bookmarks.removeLast(bookmarks.count - Self.bookmarkLimit) }
    }
}
