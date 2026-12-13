import Foundation

/// Reading the saved library without ever losing it: a file that exists but cannot be read
/// (damaged, or written by a newer build) is moved aside before anything saves over it, a file
/// read with damaged entries left out is copied aside first, and a file that cannot be opened
/// is left as it is.
public enum LibraryFile {
    public enum Loaded {
        case library(LocalLibrary)
        /// Read, but `dropped` damaged entries were left out; the file as it was was copied to
        /// `keptAs` (nil when copying failed, in which case the caller must not save over it).
        case partly(LocalLibrary, dropped: Int, keptAs: URL?)
        /// No file yet (first launch).
        case missing
        /// The file is there but could not be opened, as before the phone's first unlock after a
        /// restart: left as it is to be read again; the caller must not save over it.
        case locked
        /// The file could not be read; it was kept at `keptAs` (nil when even moving it failed,
        /// in which case the caller must not save over it).
        case unreadable(keptAs: URL?)
    }

    /// Copies kept beside the library (unreadable or partly damaged files), newest last.
    public static let keptLimit = 5

    public static func load(from url: URL, now: Date) -> Loaded {
        let files = FileManager.default
        guard files.fileExists(atPath: url.path) else { return .missing }
        let decoder = JSONDecoder()
        let dropped = DroppedEntries()
        decoder.userInfo[.droppedEntries] = dropped
        guard let data = try? Data(contentsOf: url) else { return .locked }
        if let library = try? decoder.decode(LocalLibrary.self, from: data) {
            guard dropped.count > 0 else { return .library(library) }
            let copy = keptURL(for: url, at: now)
            guard (try? files.copyItem(at: url, to: copy)) != nil else {
                return .partly(library, dropped: dropped.count, keptAs: nil)
            }
            pruneKept(beside: url)
            return .partly(library, dropped: dropped.count, keptAs: copy)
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

    /// The copies kept beside `url`, oldest first.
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
