import Foundation

/// Listen later (Tripod's Someday list): songs, albums and playlists saved to get to one day,
/// oldest first. A song leaves once it plays and a list once it starts playing.
extension LocalLibrary {
    public static let laterLimit = 300

    /// A song by its video, a list by its page.
    static func laterKey(_ item: MediaItem) -> String {
        item.isTrack ? "song|" + (item.videoId ?? item.title) : listKey(item)
    }

    public func isLater(_ item: MediaItem) -> Bool {
        let key = Self.laterKey(item)
        return later.contains { Self.laterKey($0) == key }
    }

    /// Adds a song, album or playlist to the end of Listen later or takes it out; returns whether
    /// it is now there. Artists and songs without a video are not kept; past the limit the
    /// oldest goes.
    @discardableResult
    public mutating func toggleLater(_ item: MediaItem) -> Bool {
        let key = Self.laterKey(item)
        if let index = later.firstIndex(where: { Self.laterKey($0) == key }) {
            later.remove(at: index)
            return false
        }
        guard item.kind != .artist, !item.isTrack || item.videoId != nil else { return false }
        later.append(item)
        if later.count > Self.laterLimit { later.removeFirst(later.count - Self.laterLimit) }
        return true
    }
}
