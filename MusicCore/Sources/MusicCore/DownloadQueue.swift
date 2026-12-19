import Foundation

/// The download queue's rules, apart from the hidden page that plays each song: what waits, the
/// song the page is on, the songs the page has left whose whole files still come, tries (a failed song is tried once more at the front, then listed as
/// failed), pausing (the song goes back to the front), cancelling and trying failed songs again.
/// Saved across launches with the songs downloading first, so a closed app picks them up again.
public struct DownloadQueue: Equatable, Sendable {
    public private(set) var waiting: [MediaItem] = []
    /// The song the page is on.
    public private(set) var current: MediaItem?
    /// Songs the page has left, oldest first: their whole files are still being fetched or checked.
    public private(set) var finishing: [MediaItem] = []
    public private(set) var failed: [MediaItem] = []
    /// Tries so far per song, while it is queued.
    public private(set) var attempts: [String: Int] = [:]

    public static let maxAttempts = 2
    /// Most songs finishing while the page is on another.
    public static let maxFinishing = 3

    public init(saved: [MediaItem] = []) {
        waiting = saved
    }

    /// The songs downloading, oldest first.
    public var downloading: [MediaItem] { finishing + (current.map { [$0] } ?? []) }

    /// What to save: the songs downloading first, then the ones waiting.
    public var saved: [MediaItem] { downloading + waiting }

    public var isActive: Bool { !saved.isEmpty }

    /// Downloading or waiting.
    public func contains(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return saved.contains { $0.videoId == videoId }
    }

    /// Downloading now: on the page, or finishing.
    public func isDownloading(_ videoId: String) -> Bool {
        downloading.contains { $0.videoId == videoId }
    }

    public func isFinishing(_ videoId: String) -> Bool {
        finishing.contains { $0.videoId == videoId }
    }

    /// Queues songs not queued yet (the caller leaves out songs already on the phone); they leave
    /// the failed list and start with no tries. Returns the songs added.
    @discardableResult
    public mutating func add(_ items: [MediaItem]) -> [MediaItem] {
        var seen = Set(saved.compactMap(\.videoId))
        let new = items.filter { item in
            guard let videoId = item.videoId else { return false }
            return seen.insert(videoId).inserted
        }
        let ids = Set(new.compactMap(\.videoId))
        failed.removeAll { ids.contains($0.videoId ?? "") }
        for id in ids { attempts[id] = nil }
        waiting += new
        return new
    }

    /// Starts the next song, passing over songs `isDone` says are already on the phone (returned
    /// in `skipped`). Nil when the page is on a song or nothing waits.
    public mutating func start(isDone: (String) -> Bool) -> (item: MediaItem?, skipped: [String]) {
        guard current == nil else { return (nil, []) }
        var skipped: [String] = []
        while !waiting.isEmpty {
            let item = waiting.removeFirst()
            guard let videoId = item.videoId else { continue }
            if isDone(videoId) {
                skipped.append(videoId)
                attempts[videoId] = nil
                continue
            }
            current = item
            return (item, skipped)
        }
        return (nil, skipped)
    }

    /// The current song's whole file no longer needs the page: it finishes by itself, and the page
    /// is free for the next song. False when nothing waits or enough songs are finishing.
    public mutating func leaveCurrent() -> Bool {
        guard let item = current, !waiting.isEmpty, finishing.count < Self.maxFinishing else { return false }
        current = nil
        finishing.append(item)
        return true
    }

    /// A song downloading is on the phone.
    public mutating func finish(_ videoId: String) {
        attempts[videoId] = nil
        if current?.videoId == videoId { current = nil }
        finishing.removeAll { $0.videoId == videoId }
    }

    /// Finishing songs (of `videoIds`, or all) whose files will not come: back to the front, in
    /// order, without counting a try. Returns them.
    @discardableResult
    public mutating func returnFinishing(_ videoIds: Set<String>? = nil) -> [MediaItem] {
        let back = finishing.filter { videoIds?.contains($0.videoId ?? "") ?? true }
        finishing.removeAll { item in back.contains { $0.videoId == item.videoId } }
        waiting.insert(contentsOf: back, at: 0)
        return back
    }

    public enum Outcome: Equatable, Sendable { case retrying, failed }

    /// The current song did not come out whole: back to the front for one more try, else
    /// listed as failed. Nil when the page was on none.
    @discardableResult
    public mutating func failCurrent() -> Outcome? {
        guard let item = current, let videoId = item.videoId else { return nil }
        current = nil
        let tries = (attempts[videoId] ?? 0) + 1
        if tries < Self.maxAttempts {
            attempts[videoId] = tries
            waiting.insert(item, at: 0)
            return .retrying
        }
        attempts[videoId] = nil
        failed.append(item)
        return .failed
    }

    /// Downloading has to wait (offline, in the background): the songs downloading go back to the
    /// front, in order, without counting a try. Returns them.
    @discardableResult
    public mutating func pause() -> [MediaItem] {
        let items = downloading
        current = nil
        finishing = []
        waiting.insert(contentsOf: items, at: 0)
        return items
    }

    /// Takes songs out of the queue; returns whether the page's song was one of them.
    @discardableResult
    public mutating func cancel(_ videoIds: Set<String>) -> Bool {
        waiting.removeAll { videoIds.contains($0.videoId ?? "") }
        finishing.removeAll { videoIds.contains($0.videoId ?? "") }
        for id in videoIds { attempts[id] = nil }
        guard let id = current?.videoId, videoIds.contains(id) else { return false }
        current = nil
        return true
    }

    public mutating func cancelAll() {
        waiting = []
        current = nil
        finishing = []
        attempts = [:]
    }

    /// Empties the failed list, returning its songs to queue again.
    public mutating func takeFailed() -> [MediaItem] {
        defer { failed = [] }
        return failed
    }
}
