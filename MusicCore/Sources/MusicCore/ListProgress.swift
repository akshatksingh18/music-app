import Foundation

/// The song each phone list (liked songs, a phone playlist) was last at when played in order,
/// so its page can offer "Continue from <song>".
public struct ListProgress: Codable, Equatable, Sendable {
    /// List ID (`LocalLibrary.likedListId`, `phoneListId`) to the song's video ID.
    public private(set) var last: [String: String] = [:]

    public init() {}

    /// Notes the song playing in a list; returns whether anything changed.
    @discardableResult
    public mutating func played(_ videoId: String, inList listId: String) -> Bool {
        guard last[listId] != videoId else { return false }
        last[listId] = videoId
        return true
    }

    /// Forgets a list (played through to its end, or deleted).
    public mutating func forget(_ listId: String) {
        last[listId] = nil
    }

    /// The progress saved before, read late (before the first unlock settings read empty), with
    /// the songs noted since on top.
    public func recovered(_ saved: ListProgress) -> ListProgress {
        var merged = saved
        merged.last.merge(last) { _, noted in noted }
        return merged
    }

    /// Where Continue starts in the list as shown: the song it was at, when that is still in the
    /// list and not its first song (Play does that).
    public func continueIndex(inList listId: String?, items: [MediaItem]) -> Int? {
        guard let listId, let videoId = last[listId],
              let index = items.firstIndex(where: { $0.videoId == videoId }), index > 0 else { return nil }
        return index
    }
}
