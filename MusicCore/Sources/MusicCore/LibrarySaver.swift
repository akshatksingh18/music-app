import Foundation

/// Writes the library file off the main thread, in order, and coalesced: a change made while a
/// write waits replaces what that write saves, so a burst of changes is one write and the
/// screen never waits on encoding a large library. A write that fails (the phone full) keeps
/// its library to write again with the next save or flush, and is reported.
public final class LibrarySaver: @unchecked Sendable {
    private let url: URL
    private let options: Data.WritingOptions
    private let queue = DispatchQueue(label: "library.save", qos: .utility)
    private let lock = NSLock()
    private var pending: LocalLibrary?
    /// The library of a write that failed, until a write succeeds.
    private var unsaved: LocalLibrary?
    private var finished = 0
    private var report: (@Sendable (String?) -> Void)?

    /// Called on the saving queue: the reason when a write fails, nil when a write succeeds
    /// after one failed.
    public var onFailure: (@Sendable (String?) -> Void)? {
        get { lock.lock(); defer { lock.unlock() }; return report }
        set { lock.lock(); report = newValue; lock.unlock() }
    }

    /// Whether the last write failed (its changes are not on disk yet).
    public var isFailing: Bool {
        lock.lock()
        defer { lock.unlock() }
        return unsaved != nil
    }

    /// Writes finished (for tests).
    public var writes: Int {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    public init(url: URL, options: Data.WritingOptions = [.atomic]) {
        self.url = url
        self.options = options
    }

    /// Saves `library` soon; a later call before the write starts replaces it.
    public func save(_ library: LocalLibrary) {
        lock.lock()
        let scheduled = pending != nil
        pending = library
        lock.unlock()
        if !scheduled { queue.async { self.writePending() } }
    }

    /// Waits until every save asked for so far is on disk (before the app is suspended).
    public func flush() {
        queue.sync { writePending() }
    }

    private func writePending() {
        lock.lock()
        let library = pending ?? unsaved
        let failedBefore = unsaved != nil
        pending = nil
        lock.unlock()
        guard let library, let data = try? JSONEncoder().encode(library) else { return }
        do {
            try data.write(to: url, options: options)
            lock.lock()
            unsaved = nil
            finished += 1
            lock.unlock()
            if failedBefore { onFailure?(nil) }
        } catch {
            lock.lock()
            // A newer change waiting replaces this one; otherwise this one waits for a retry.
            unsaved = library
            lock.unlock()
            onFailure?(error.localizedDescription)
        }
    }
}
