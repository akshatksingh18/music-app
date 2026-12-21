import Foundation

/// A playlist's saved audio and outstanding tracks, independent of the visible search or sort.
/// Read the saved duration rather than assuming a catalogue recording has the same length.
public struct OfflineCheck: Sendable {
    public let total: Int
    public let ready: Int
    public let seconds: TimeInterval
    public let unknownDurations: Int
    public let missing: [MediaItem]
    public let queuedIDs: Set<String>
    public let toDownload: [MediaItem]

    public init(tracks: [MediaItem], library: OfflineLibrary, queue: DownloadQueue) {
        let files = Dictionary(library.songs.map { ($0.videoId, $0.duration) }, uniquingKeysWith: { first, _ in first })
        let waiting = Set(queue.saved.compactMap(\.videoId))
        var seen = Set<String>(), pending = Set<String>()
        var absent = [MediaItem](), availableToQueue = [MediaItem]()
        var length: TimeInterval = 0
        var unknown = 0
        for track in tracks {
            guard track.isTrack, let id = track.videoId, !id.isEmpty, seen.insert(id).inserted else { continue }
            if let duration = files[id] {
                if duration.isFinite, duration > 0 { length += duration } else { unknown += 1 }
            } else {
                absent.append(track)
                if waiting.contains(id) { pending.insert(id) } else { availableToQueue.append(track) }
            }
        }
        total = seen.count
        ready = seen.count - absent.count
        seconds = length
        unknownDurations = unknown
        missing = absent
        queuedIDs = pending
        toDownload = availableToQueue
    }

    /// A separate album or playlist download may already own part of this queue.
    public func cancellable(from submitted: Set<String>) -> [MediaItem] {
        missing.filter { queuedIDs.contains($0.id) && submitted.contains($0.id) }
    }
}
