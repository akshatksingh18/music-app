import Foundation

/// Writes the library file off the main thread, in order, and coalesced: a change made while a
/// write waits replaces what that write saves, so a burst of changes is one write and the
/// screen never waits on encoding a large library.
public final class LibrarySaver: @unchecked Sendable {
    private let url: URL
    private let options: Data.WritingOptions
    private let queue = DispatchQueue(label: "library.save", qos: .utility)
    private let lock = NSLock()
    private var pending: LocalLibrary?
    private var finished = 0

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
        let library = pending
        pending = nil
        lock.unlock()
        guard let library, let data = try? JSONEncoder().encode(library) else { return }
        try? data.write(to: url, options: options)
        lock.lock()
        finished += 1
        lock.unlock()
    }
}
