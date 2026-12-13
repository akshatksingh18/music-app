import Foundation

/// Reading the saved library without ever losing it: a file that exists but cannot be read
/// (damaged, or written by a newer build) is moved aside before anything saves over it.
public enum LibraryFile {
    public enum Loaded {
        case library(LocalLibrary)
        /// No file yet (first launch).
        case missing
        /// The file could not be read; it was kept at `keptAs` (nil when even moving it failed,
        /// in which case the caller must not save over it).
        case unreadable(keptAs: URL?)
    }

    /// Unreadable copies kept beside the library, newest last.
    public static let keptLimit = 5

    public static func load(from url: URL, now: Date) -> Loaded {
        let files = FileManager.default
        guard files.fileExists(atPath: url.path) else { return .missing }
        if let data = try? Data(contentsOf: url),
           let library = try? JSONDecoder().decode(LocalLibrary.self, from: data) {
            return .library(library)
        }
        let kept = keptURL(for: url, at: now)
        do {
            try files.moveItem(at: url, to: kept)
        } catch {
            return .unreadable(keptAs: nil)
        }
        pruneKept(beside: url)
        return .unreadable(keptAs: kept)
    }

    /// `library-unreadable-20261213-104500.json` beside `library.json`.
    static func keptURL(for url: URL, at date: Date) -> URL {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        let name = url.deletingPathExtension().lastPathComponent
        var kept = url.deletingLastPathComponent().appendingPathComponent("\(name)-unreadable-\(formatter.string(from: date)).json")
        var extra = 1
        while FileManager.default.fileExists(atPath: kept.path) {
            extra += 1
            kept = url.deletingLastPathComponent().appendingPathComponent("\(name)-unreadable-\(formatter.string(from: date))-\(extra).json")
        }
        return kept
    }

    /// The unreadable copies kept beside `url`, oldest first.
    public static func kept(beside url: URL) -> [URL] {
        let prefix = url.deletingPathExtension().lastPathComponent + "-unreadable-"
        let folder = url.deletingLastPathComponent()
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.filter { $0.hasPrefix(prefix) && $0.hasSuffix(".json") }.sorted()
            .map { folder.appendingPathComponent($0) }
    }

    private static func pruneKept(beside url: URL) {
        let all = kept(beside: url)
        for old in all.dropLast(keptLimit) { try? FileManager.default.removeItem(at: old) }
    }
}
