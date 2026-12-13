import Foundation

/// A daily copy of the phone library in a folder Akshat picks once (iCloud Drive or On My
/// iPhone), written when the app goes to the background. The folder is kept as a
/// security-scoped bookmark; the file is overwritten each time.
@MainActor
enum AutoBackup {
    static let bookmarkKey = "autoBackupBookmark"
    static let folderNameKey = "autoBackupFolderName"
    static let lastKey = "lastAutoBackup"
    static let problemKey = "autoBackupProblem"
    static let fileName = "Music App library.json"
    /// At most one write in this many seconds.
    static let interval: TimeInterval = 20 * 3600

    enum Problem: LocalizedError {
        case noFolder
        var errorDescription: String? { "No backup folder is set, or it is gone. Choose it again." }
    }

    static var isOn: Bool { UserDefaults.standard.data(forKey: bookmarkKey) != nil }

    /// Remembers the folder picked in the file browser and writes the first copy into it.
    static func setFolder(_ url: URL, library: LibraryStore) throws {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
        UserDefaults.standard.set(url.lastPathComponent, forKey: folderNameKey)
        try write(library)
    }

    static func turnOff() {
        for key in [bookmarkKey, folderNameKey, lastKey, problemKey] { UserDefaults.standard.removeObject(forKey: key) }
    }

    /// Writes a copy if the last one is older than a day; problems are kept for Settings to show.
    static func runIfDue(_ library: LibraryStore) {
        // Never a copy of the empty library shown before the file could be read.
        guard isOn, !library.fileUnread else { return }
        let last = UserDefaults.standard.double(forKey: lastKey)
        guard Date().timeIntervalSince1970 - last >= interval else { return }
        try? write(library)
    }

    static func write(_ library: LibraryStore) throws {
        do {
            guard let folder = resolveFolder() else { throw Problem.noFolder }
            let data = try library.backupData()
            let scoped = folder.startAccessingSecurityScopedResource()
            defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
            var coordinatorError: NSError?
            var writeError: Error?
            NSFileCoordinator().coordinate(writingItemAt: folder.appendingPathComponent(fileName), options: .forReplacing,
                                           error: &coordinatorError) { target in
                do { try data.write(to: target, options: .atomic) } catch { writeError = error }
            }
            if let failure = coordinatorError ?? writeError { throw failure }
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastKey)
            UserDefaults.standard.removeObject(forKey: problemKey)
        } catch {
            UserDefaults.standard.set(error.localizedDescription, forKey: problemKey)
            throw error
        }
    }

    private static func resolveFolder() -> URL? {
        guard let bookmark = UserDefaults.standard.data(forKey: bookmarkKey) else { return nil }
        var stale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else {
            return nil
        }
        if stale {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if let fresh = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(fresh, forKey: bookmarkKey)
            }
        }
        return url
    }
}
