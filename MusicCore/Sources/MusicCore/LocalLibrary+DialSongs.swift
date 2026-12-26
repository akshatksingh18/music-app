import Foundation

/// Songs kept in Home's Speed dial (YouTube Music's pins): first there, whatever plays.
extension LocalLibrary {
    /// Speed dial holds nine songs, so no more than that can stay.
    public static let dialLimit = 9

    public func isInDial(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return dialSongs.contains { $0.videoId == videoId }
    }

    /// Keeps a song (after the ones kept before) or lets it go; false when nine are kept already.
    @discardableResult
    public mutating func toggleDial(_ item: MediaItem) -> Bool {
        guard let videoId = item.videoId else { return false }
        if let index = dialSongs.firstIndex(where: { $0.videoId == videoId }) {
            dialSongs.remove(at: index)
            return true
        }
        guard dialSongs.count < Self.dialLimit else { return false }
        dialSongs.append(item)
        return true
    }

    /// Reorders the kept songs (Edit Speed dial), as a list's drag does.
    public mutating func moveDial(from source: IndexSet, to destination: Int) {
        dialSongs.reorder(from: source, to: destination)
    }

    /// Lets the kept songs at `offsets` go (Edit Speed dial).
    public mutating func removeDial(at offsets: IndexSet) {
        for index in offsets.sorted().reversed() where dialSongs.indices.contains(index) { dialSongs.remove(at: index) }
    }
}
