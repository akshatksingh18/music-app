import Foundation
import MusicCore
import Observation

/// The phone's own library (likes, playlists, history, recent searches), saved as one JSON file
/// in Application Support. Only account sync (Settings, off unless turned on) sends any of it.
@MainActor
@Observable
final class LibraryStore {
    private(set) var library: LocalLibrary
    /// The library changed and was saved (downloaded lists follow it). Set by MusicService.
    @ObservationIgnored var onChange: (() -> Void)?

    /// The last removal, offered for a few seconds as Undo at the bottom of the screen, or a
    /// short notice (songs queued, added or liked) with no Undo.
    private(set) var undoNote: UndoNote?

    struct UndoNote: Identifiable {
        let id = UUID()
        let message: String
        let change: LibraryChange?
        /// Undo for something outside the library file (the cleared queue).
        var restore: (@MainActor () -> Void)?

        var opensQueue = false
        var editSong: MediaItem?
        var canUndo: Bool { change != nil || restore != nil }
    }

    /// Shows a short notice at the bottom of the screen.
    func notify(_ message: String, opensQueue: Bool = false) {
        undoNote = UndoNote(message: message, change: nil, opensQueue: opensQueue)
    }

    /// A notice with Undo that runs `restore` (for changes outside the library file).
    func notify(_ message: String, editSong: MediaItem? = nil, undo restore: @escaping @MainActor () -> Void) {
        undoNote = UndoNote(message: message, change: nil, restore: restore, editSong: editSong)
    }

    @ObservationIgnored private let fileURL: URL
    /// Writes the file off the main thread, a burst of changes as one write (`LibrarySaver`).
    @ObservationIgnored private let saver: LibrarySaver
    /// The saved file could not be read or moved aside: nothing saves over it this session.
    @ObservationIgnored private var keepsFileAsIs = false
    /// The saved file could not be opened at launch (phone not unlocked since a restart): it is
    /// read again when the app comes to the front (`readFileAgain`).
    @ObservationIgnored private(set) var fileUnread = false
    /// A save failed and Akshat was told; cleared when one succeeds.
    @ObservationIgnored private var toldSaveFailed = false

    init() {
        fileURL = Self.fileURL
        saver = LibrarySaver(url: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        // A file that cannot be read is moved aside (`LibraryFile`), never saved over.
        switch LibraryFile.load(from: fileURL, now: Date()) {
        case .library(let saved):
            library = saved
        case .partly(let saved, let dropped, let kept):
            library = saved
            keepsFileAsIs = kept == nil
            notify("\(dropped) damaged \(dropped == 1 ? "entry was" : "entries were") left out of your library; the file as it was is kept.")
        case .missing:
            library = LocalLibrary()
        case .locked:
            library = LocalLibrary()
            keepsFileAsIs = true
            fileUnread = true
        case .unreadable(let kept):
            library = LocalLibrary()
            keepsFileAsIs = kept == nil
            notify(kept == nil
                ? "Your library could not be read, so changes are not saved this time. Open Settings → Backup & restore."
                : "Your library could not be read; it was kept aside. Open Settings → Backup & restore.")
        }
        library.dropEndedSnoozes(now: Date())
        saver.onFailure = { [weak self] reason in
            Task { @MainActor in self?.saveFailed(reason) }
        }
    }

    /// Reads the file launch could not open (the app is in front, so the phone is unlocked);
    /// changes made meanwhile are merged into it, nothing lost.
    func readFileAgain() {
        guard fileUnread else { return }
        var read: LocalLibrary
        var stayAsIs = false
        switch LibraryFile.load(from: fileURL, now: Date()) {
        case .locked:
            return
        case .library(let saved):
            read = saved
        case .partly(let saved, let dropped, let kept):
            read = saved
            notify("\(dropped) damaged \(dropped == 1 ? "entry was" : "entries were") left out of your library; the file as it was is kept.")
            stayAsIs = kept == nil
        case .missing:
            read = LocalLibrary()
        case .unreadable(let kept):
            fileUnread = false
            keepsFileAsIs = kept == nil
            notify("Your library could not be read; it was kept aside. Open Settings → Backup & restore.")
            save()
            return
        }
        _ = read.merge(library, now: Date())
        read.dropEndedSnoozes(now: Date())
        library = read
        fileUnread = false
        keepsFileAsIs = stayAsIs
        save()
    }

    /// A write failed (`reason`) or, nil, succeeded again: told once each way. The changes stay
    /// in memory and are written with the next change or when the app goes to the background.
    private func saveFailed(_ reason: String?) {
        if let reason {
            guard !toldSaveFailed else { return }
            toldSaveFailed = true
            notify("Your library could not be saved (\(reason)). Changes are kept and tried again with the next one; free some space.")
        } else if toldSaveFailed {
            toldSaveFailed = false
            notify("Your library is saved again.")
        }
    }

    nonisolated static var fileURL: URL {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return folder.appendingPathComponent("library.json")
    }

    /// The library as last saved, read straight from the file (for Shortcuts' playlist lists,
    /// which should not start the player).
    nonisolated static func saved() -> LocalLibrary? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(LocalLibrary.self, from: data)
    }

    func isLiked(_ videoId: String?) -> Bool { library.isLiked(videoId) }

    func toggleLike(_ item: MediaItem) {
        if let videoId = item.videoId, library.isLiked(videoId) {
            offerUndo(library.unlike([videoId]), "Removed from liked songs")
        } else if library.toggleLike(item) {
            noteCollected(library.collectLikes([item], at: Date()))
        }
        save()
    }

    /// A notice naming the playlists that took a liked song (Add songs I like here too).
    private func noteCollected(_ names: [String]) {
        guard let first = names.first else { return }
        notify("Also added to " + (names.count == 1 ? first : "\(first) and \(names.count - 1) more"))
    }

    /// Unlikes several songs at once, with Undo.
    func unlike(_ items: [MediaItem]) {
        let change = library.unlike(Set(items.compactMap(\.videoId)))
        offerUndo(change, "Removed \(MusicService.songs(items.count)) from liked songs")
        save()
    }

    /// Puts back what the last removal took out.
    func undoLast() {
        guard let note = undoNote else { return }
        undoNote = nil
        if let restore = note.restore {
            restore()
            return
        }
        guard let change = note.change else { return }
        library.undo(change, at: Date())
        save()
    }

    func dismissUndo(_ id: UUID) {
        if undoNote?.id == id { undoNote = nil }
    }

    func offerUndo(_ change: LibraryChange?, _ message: String) {
        guard let change else { return }
        undoNote = UndoNote(message: message, change: change)
    }

    private func removalMessage(_ change: LibraryChange?, from id: UUID) -> String {
        let name = playlist(id)?.name ?? "the playlist"
        guard case .removedFromPlaylist(_, let placed) = change, placed.count > 1 else { return "Removed from \(name)" }
        return "Removed \(MusicService.songs(placed.count)) from \(name)"
    }

    func recordPlay(_ item: MediaItem, from: String? = nil) {
        library.recordPlay(item, at: Date(), from: from)
        save()
    }

    /// Saves a new smart playlist or the edits to one; its id.
    @discardableResult
    func saveSmartPlaylist(_ smart: SmartPlaylist) -> UUID {
        let id = library.addSmartPlaylist(smart)
        save()
        return id
    }

    /// Keeps the moment a song is at, with a notice.
    func addBookmark(_ item: MediaItem, at position: Double) {
        guard let bookmark = library.addBookmark(item, at: position, now: Date()) else { return }
        save()
        notify("Bookmarked \(formatTime(bookmark.position)) of \(item.title)")
    }

    /// Deletes a bookmark, with Undo.
    func deleteBookmark(_ bookmark: Bookmark) {
        library.deleteBookmark(bookmark.id)
        save()
        notify("Deleted the bookmark") { [weak self] in
            self?.library.restoreBookmark(bookmark)
            self?.save()
        }
    }

    func deleteSmartPlaylist(_ id: UUID) {
        library.deleteSmartPlaylist(id)
        save()
    }

    func recordSkip(_ item: MediaItem) {
        library.recordSkip(item, at: Date())
        save()
    }

    func forgetSkip(of videoId: String, since: Date) {
        library.forgetSkip(of: videoId, since: since)
        save()
    }

    /// Off in Settings → Privacy & history: searches are neither kept nor shown.
    static let rememberSearchesKey = "rememberSearches"

    /// Keeps a search unless searches are not remembered or a private session is on.
    func recordSearch(_ query: String) {
        guard remembersSearches else { return }
        library.recordSearch(query)
        save()
    }

    /// Keeps a result opened from Search, under the same rule.
    func recordFound(_ item: MediaItem) {
        guard remembersSearches else { return }
        library.recordFound(item)
        save()
    }

    func forgetFound(_ item: MediaItem) {
        library.forgetFound(item)
        save()
    }

    private var remembersSearches: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: Self.rememberSearchesKey) as? Bool ?? true
            && (defaults.object(forKey: MusicService.privateUntilKey) as? Date ?? .distantPast) <= Date()
    }

    func forgetSearch(_ query: String) {
        library.forgetSearch(query)
        save()
    }

    func clearRecentSearches() {
        library.recentSearches = []
        library.recentFound = []
        save()
    }

    @discardableResult
    func createPlaylist(named name: String) -> UUID {
        let id = library.createPlaylist(named: name, at: Date())
        save()
        return id
    }

    /// Adds songs to liked songs unless already there; returns how many were new. New ones also
    /// go to playlists that collect likes unless `collect` is false (a Spotify import).
    @discardableResult
    func like(_ items: [MediaItem], collect: Bool = true) -> Int {
        let known = Set(library.liked.compactMap(\.videoId))
        let added = library.like(items)
        if collect, added > 0 {
            library.collectLikes(items.filter { $0.videoId.map { !known.contains($0) } ?? false }, at: Date())
        }
        save()
        return added
    }

    @discardableResult
    func createPlaylist(named name: String, items: [MediaItem]) -> UUID {
        let id = library.createPlaylist(named: name, items: items, at: Date())
        save()
        return id
    }

    /// The Settings switch "Like songs you add to playlists" (Apple Music's Add Playlist Songs).
    static let likeAddsKey = "likePlaylistAdds"

    func add(_ item: MediaItem, toPlaylist id: UUID) {
        add([item], toPlaylist: id)
    }

    /// Adds songs to a playlist, leaving out ones already in it; returns how many went in. With
    /// the switch on, songs not liked yet are liked too (and go to playlists that collect likes).
    @discardableResult
    func add(_ items: [MediaItem], toPlaylist id: UUID) -> Int {
        let now = Date()
        let (added, liked) = library.add(items, toPlaylist: id, at: now,
                                         liking: UserDefaults.standard.bool(forKey: Self.likeAddsKey))
        if !liked.isEmpty { library.collectLikes(liked, at: now) }
        save()
        return added
    }

    func removeItems(at offsets: IndexSet, fromPlaylist id: UUID) {
        let change = library.removeUndoably(at: offsets, fromPlaylist: id, at: Date())
        offerUndo(change, removalMessage(change, from: id))
        save()
    }

    func moveItems(from source: IndexSet, to destination: Int, inPlaylist id: UUID) {
        guard let index = library.playlists.firstIndex(where: { $0.id == id }) else { return }
        library.playlists[index].items.move(fromOffsets: source, toOffset: destination)
        save()
    }

    func renamePlaylist(_ id: UUID, to name: String) {
        library.renamePlaylist(id, to: name)
        save()
    }

    func deletePlaylist(_ id: UUID) {
        let name = playlist(id)?.name ?? "playlist"
        offerUndo(library.deleteUndoably(id), "Deleted \(name)")
        save()
    }

    /// Puts a playlist from Library → Recently deleted back.
    func restoreDeleted(_ entry: DeletedPlaylist) {
        guard library.restoreDeleted(entry.id) else { return }
        save()
        notify("Restored \(entry.playlist.name)")
    }

    /// Deletes a playlist in Recently deleted for good.
    func forgetDeleted(_ id: UUID) {
        library.forgetDeleted(id)
        save()
    }

    /// Adds the artist and album links YouTube Music gave for a song to its copies in the library
    /// (history, liked songs, playlists), so their menus can open those pages.
    func enrich(_ item: MediaItem) {
        guard let videoId = item.videoId, item.artistId != nil || item.albumId != nil else { return }
        var changed = false
        func fill(_ target: inout MediaItem) {
            guard target.videoId == videoId else { return }
            if target.artistId == nil, let artistId = item.artistId {
                target.artistId = artistId
                changed = true
            }
            if target.albumId == nil, let albumId = item.albumId {
                target.albumId = albumId
                changed = true
            }
            if target.album.isEmpty, !item.album.isEmpty {
                target.album = item.album
                changed = true
            }
        }
        for index in library.history.indices.prefix(5) { fill(&library.history[index].item) }
        for index in library.liked.indices { fill(&library.liked[index]) }
        for list in library.playlists.indices {
            for index in library.playlists[list].items.indices { fill(&library.playlists[list].items[index]) }
        }
        if changed { save() }
    }

    func playlist(_ id: UUID) -> LocalPlaylist? {
        library.playlists.first { $0.id == id }
    }

    func playlist(_ id: UUID, contains videoId: String?) -> Bool { library.playlist(id, contains: videoId) }

    /// Later copies of a song in a playlist (or liked songs, `id` nil), as Remove duplicates counts them.
    func duplicateCount(inPlaylist id: UUID?) -> Int {
        LocalLibrary.duplicateOffsets(id.flatMap { playlist($0)?.items } ?? library.liked).count
    }

    /// Takes the later copies out of a playlist (or liked songs, `id` nil), with Undo.
    func removeDuplicates(inPlaylist id: UUID?) {
        let message = { (count: Int) in "Removed \(count) duplicate\(count == 1 ? "" : "s")" }
        if let id {
            guard let items = playlist(id)?.items else { return }
            let offsets = LocalLibrary.duplicateOffsets(items)
            guard !offsets.isEmpty else { return }
            offerUndo(library.removeUndoably(at: offsets, fromPlaylist: id, at: Date()), message(offsets.count))
        } else {
            let liked = library.liked
            let offsets = LocalLibrary.duplicateOffsets(liked)
            // Liked songs are unliked by ID: keep any ID a kept copy also has.
            let kept = Set(liked.indices.filter { !offsets.contains($0) }.compactMap { liked[$0].videoId })
            let ids = Set(offsets.compactMap { liked[$0].videoId }).subtracting(kept)
            guard !ids.isEmpty else { return }
            offerUndo(library.unlike(ids), message(ids.count))
        }
        save()
    }

    func remove(_ videoId: String, fromPlaylist id: UUID) {
        let change = library.removeUndoably(videoId, fromPlaylist: id, at: Date())
        offerUndo(change, removalMessage(change, from: id))
        save()
    }

    func isFollowing(_ browseId: String?) -> Bool { library.isFollowing(browseId) }

    func toggleFollow(_ artist: MediaItem) {
        library.toggleFollow(artist)
        save()
    }

    func removePlays(at offsets: IndexSet) {
        library.removePlays(at: offsets)
        save()
    }

    func clearHistory() {
        library.clearHistory()
        save()
    }

    /// Spotify's listening history as months (replacing the months it covers), then its top
    /// songs swapped for the YouTube Music songs found.
    func importSpotifyMonths(_ months: [MonthSummary]) {
        library.importSpotifyMonths(months)
        save()
    }

    func applySpotifyMatches(_ matches: [SpotifyTrack: MediaItem]) {
        library.applySpotifyMatches(matches)
        save()
    }

    func isSaved(_ item: MediaItem) -> Bool { library.isSaved(item) }

    func toggleSaved(_ item: MediaItem) {
        library.toggleSaved(item)
        save()
    }

    /// Notes a list that started playing, for Home's Jump back in.
    func noteList(_ item: MediaItem) {
        library.noteList(item)
        save()
    }

    /// Takes a list out of Jump back in, with Undo.
    func forgetList(_ item: MediaItem) {
        guard let index = library.forgetList(item) else { return }
        save()
        notify("Removed \(item.title) from Jump back in") { [weak self] in
            self?.library.restoreList(item, at: index)
            self?.save()
        }
    }

    /// The whole library as a backup file's contents.
    func backupData() throws -> Data {
        try LibraryBackup(library: library, exportedAt: Date()).encoded()
    }

    /// Merges a backup file (or a copied `library.json`) into the library; nothing here is lost.
    func restore(from data: Data) throws -> MergeSummary {
        let other = try LibraryBackup.library(from: data)
        let summary = library.merge(other, now: Date())
        save()
        return summary
    }

    /// Applies a change to the library and saves it (for the store's extensions in other files).
    @discardableResult
    func update<Result>(_ change: (inout LocalLibrary) -> Result) -> Result {
        let result = change(&library)
        save()
        return result
    }

    private func save() {
        defer { onChange?() }
        guard !keepsFileAsIs else { return }
        saver.save(library)
    }

    /// Puts every change on disk now (the app is going to the background).
    func flushSaves() {
        saver.flush()
    }
}
