import Foundation
import MusicCore
import Observation

/// Songs saved for offline listening, as CAF files with a copy of their artwork in Application
/// Support (not backed up): songs Akshat downloaded (kept until he removes them) and, when that
/// setting is on, songs played to their end (kept under the size limit). `Downloader` and
/// `OfflineTest` hand over each whole song; `SavedPlayer` plays them.
@MainActor
@Observable
final class Downloads {
    private(set) var library: OfflineLibrary
    private(set) var limitMB: Int
    /// Lists downloaded whole (Liked songs, phone playlists): songs added to them later download
    /// too, as in Spotify (`DownloadedLists`).
    private(set) var keptLists: DownloadedLists

    /// The liked songs' IDs, kept longest when space runs out. Set by AppModel.
    @ObservationIgnored var likedIds: () -> Set<String> = { [] }
    /// The song playing, never deleted to make room.
    @ObservationIgnored var playingId: () -> String? = { nil }
    @ObservationIgnored var log: ((String) -> Void)?
    /// The saved list could not be read at launch (an early launch can read no settings): it is
    /// read again in front and never saved over before that.
    @ObservationIgnored private var listUnread = false
    /// The same for the downloaded lists (`keptLists`).
    @ObservationIgnored private var keptListsUnread = false
    @ObservationIgnored private var fetchingArtwork = false

    private static let key = "downloads"
    private static let limitKey = "downloadsLimitMB"
    private static let listsKey = "downloadedLists"
    /// Downloading pauses below this much free space on the phone.
    static let minimumFreeBytes: Int64 = 1_000_000_000

    init() {
        let stored = UserDefaults.standard.data(forKey: Self.key)
        let saved = stored.flatMap { try? JSONDecoder().decode(OfflineLibrary.self, from: $0) }
        library = saved ?? OfflineLibrary()
        let limit = UserDefaults.standard.integer(forKey: Self.limitKey)
        limitMB = limit > 0 ? limit : OfflineLibrary.defaultLimitMB
        if let data = UserDefaults.standard.data(forKey: Self.listsKey),
           let saved = try? JSONDecoder().decode(DownloadedLists.self, from: data) {
            keptLists = saved
        } else {
            keptLists = DownloadedLists()
            keptListsUnread = true
        }
        listUnread = saved == nil
        dropMissingFiles()
        // A list that was not read leaves every file be (`strayFiles`).
        removeStrayFiles()
    }

    /// Reads the saved list again if launch could not (the app is in front, so the phone is
    /// unlocked): its songs come back alongside any downloaded since.
    func readListAgain() {
        if keptListsUnread {
            keptListsUnread = false
            if let data = UserDefaults.standard.data(forKey: Self.listsKey),
               let saved = try? JSONDecoder().decode(DownloadedLists.self, from: data) {
                keptLists = keptLists.recovered(saved)
                saveLists()
            }
        }
        guard listUnread else { return }
        guard let data = UserDefaults.standard.data(forKey: Self.key),
              let saved = try? JSONDecoder().decode(OfflineLibrary.self, from: data) else {
            listUnread = false
            return
        }
        let before = library.songs.count
        library = library.recovered(saved)
        listUnread = false
        save()
        dropMissingFiles()
        if library.songs.count != before { log?("Downloads list read late: \(library.songs.count - before) songs back") }
    }

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Downloads", isDirectory: true)
    }

    /// Free space on the phone for files the app needs, if iOS says.
    static var freeBytes: Int64? {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }

    var songs: [SavedSong] { library.songs }
    var totalBytes: Int { library.totalBytes }

    func contains(_ videoId: String?) -> Bool { library.contains(videoId) }
    func song(_ videoId: String?) -> SavedSong? { library.song(videoId) }

    func audioURL(of song: SavedSong) -> URL { Self.folder.appendingPathComponent(song.fileName) }

    /// The artwork copy, if it was saved.
    func artworkURL(of song: SavedSong) -> URL? {
        let url = Self.folder.appendingPathComponent("\(song.videoId).jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The saved songs as library items, newest first, with their local artwork.
    var items: [MediaItem] { songs.map { item(of: $0) } }

    func item(of song: SavedSong) -> MediaItem { song.item(thumbnail: artworkURL(of: song)) }

    // MARK: Saving

    /// Moves a whole song's playable file in, copies its artwork, and makes room under the limit.
    func save(take: OfflineTake, file: URL, duration: Double, requested: Bool) {
        let manager = FileManager.default
        let fileName = "\(take.videoId).\(file.pathExtension)"
        let target = Self.folder.appendingPathComponent(fileName)
        do {
            try prepareFolder()
            // Downloaded again: swapped in one step, so a failure keeps the old file.
            if manager.fileExists(atPath: target.path) {
                _ = try manager.replaceItemAt(target, withItemAt: file)
            } else {
                try manager.moveItem(at: file, to: target)
            }
        } catch {
            log?("Downloads: could not keep \(take.title) (\(error.localizedDescription))")
            return
        }
        let bytes = (try? target.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? take.bytes
        let song = SavedSong(videoId: take.videoId, title: take.title.isEmpty ? take.videoId : take.title,
                             artist: take.artist, album: take.album ?? "", artworkURL: take.artworkURL,
                             duration: duration, bytes: bytes, fileName: fileName, savedAt: Date(), requested: requested)
        library.add(song)
        save()
        log?("Downloads: saved \(song.title) (\(bytes / 1024) KB)")
        if let artwork = take.artworkURL { copyArtwork(artwork, for: take.videoId) }
        makeRoom()
    }

    /// Fetches the artwork the page named (an approved request) into the downloads folder.
    private func copyArtwork(_ url: URL, for videoId: String) {
        Task { await Self.fetchArtwork(url, for: videoId) }
    }

    @discardableResult
    private static func fetchArtwork(_ url: URL, for videoId: String) async -> Bool {
        guard url.scheme == "https" else { return false }
        let target = folder.appendingPathComponent("\(videoId).jpg")
        guard let (data, response) = try? await URLSession.shared.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return false }
        return (try? data.write(to: target, options: .atomic)) != nil
    }

    /// Online at launch or back online: fetches, one at a time, the artwork copies that failed
    /// (`OfflineLibrary.missingArtwork`), so downloads show their artwork offline.
    func fetchMissingArtwork() {
        guard !fetchingArtwork else { return }
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? []
        let missing = library.missingArtwork(names)
        guard !missing.isEmpty else { return }
        fetchingArtwork = true
        Task {
            var fetched = 0
            for song in missing {
                guard let url = song.artworkURL, library.contains(song.videoId) else { continue }
                // The first failure means no connection or a blocked host: try again next time.
                guard await Self.fetchArtwork(url, for: song.videoId) else { break }
                fetched += 1
            }
            fetchingArtwork = false
            if fetched > 0 { log?("Downloads: fetched \(fetched) missing artwork cop\(fetched == 1 ? "y" : "ies")") }
        }
    }

    /// Download pressed on a song kept from playing: it is kept for good now.
    func markRequested(_ videoId: String) {
        guard let song = library.song(videoId), !song.isRequested else { return }
        library.markRequested(videoId)
        save()
    }

    func played(_ videoId: String) {
        guard library.contains(videoId) else { return }
        library.played(videoId, at: Date())
        save()
    }

    // MARK: Lists kept downloaded

    func isKept(_ listId: String?) -> Bool { keptLists.contains(listId) }

    /// Whether every song of a downloaded list, album or playlist is on the phone.
    func holds(_ listId: String?) -> Bool {
        guard let listId else { return false }
        if let songs = keptLists.known[listId] { return !songs.isEmpty && songs.allSatisfy { contains($0) } }
        guard let group = keptLists.collections.first(where: { $0.id == listId }) else { return false }
        return group.completeList && group.ids.allSatisfy { contains($0) }
    }

    /// Download pressed on a whole list: its songs now are known, later ones download too.
    func keepList(_ listId: String, songs: [String]) {
        keptLists.keep(listId, songs: songs)
        saveLists()
    }

    func remember(_ group: OfflineGroup) {
        keptLists.remember(group)
        saveLists()
    }

    func dropList(_ listId: String) {
        if keptLists.drop(listId) { saveLists() }
    }

    /// Compares each kept list with its songs now (nil: the list is gone); returns the songs
    /// added since, to download.
    func syncLists(songs: (String) -> [String]?) -> [String] {
        let (toDownload, changed) = keptLists.sync(songs: songs)
        if changed { saveLists() }
        return toDownload
    }

    private func saveLists() {
        guard !keptListsUnread else { return }
        if let data = try? JSONEncoder().encode(keptLists) { UserDefaults.standard.set(data, forKey: Self.listsKey) }
    }

    // MARK: Lyrics kept with a download, so they show offline

    func lyricsURL(of videoId: String) -> URL { Self.folder.appendingPathComponent("\(videoId).lyrics.json") }

    func lyricsData(of videoId: String) -> Data? {
        guard contains(videoId) else { return nil }
        return try? Data(contentsOf: lyricsURL(of: videoId))
    }

    func saveLyrics(_ data: Data, of videoId: String) {
        guard contains(videoId) else { return }
        try? data.write(to: lyricsURL(of: videoId), options: .atomic)
    }

    // MARK: Removing

    func setLimit(_ megabytes: Int) {
        limitMB = megabytes
        UserDefaults.standard.set(megabytes, forKey: Self.limitKey)
        makeRoom()
    }

    func remove(_ videoId: String) {
        guard let song = library.remove(videoId) else { return }
        deleteFiles(of: song)
        save()
        log?("Downloads: removed \(song.title)")
    }

    func removeAll() {
        for song in library.removeAll() { deleteFiles(of: song) }
        keptLists.removeAll()
        UserDefaults.standard.removeObject(forKey: Self.listsKey)
        save()
        log?("Downloads: all removed")
    }

    private func makeRoom() {
        let over = library.overLimit(limitMB * 1_000_000, liked: likedIds(), keeping: playingId())
        guard !over.isEmpty else { return }
        for song in over {
            library.remove(song.videoId)
            deleteFiles(of: song)
        }
        save()
        log?("Downloads: removed \(over.count) song\(over.count == 1 ? "" : "s") to stay under \(limitMB) MB")
    }

    private func deleteFiles(of song: SavedSong) {
        try? FileManager.default.removeItem(at: audioURL(of: song))
        if let artwork = artworkURL(of: song) { try? FileManager.default.removeItem(at: artwork) }
        try? FileManager.default.removeItem(at: lyricsURL(of: song.videoId))
    }

    /// Entries whose file is gone (a restore without Application Support) are dropped.
    private func dropMissingFiles() {
        let missing = library.songs.filter { !FileManager.default.fileExists(atPath: audioURL(of: $0).path) }
        guard !missing.isEmpty else { return }
        for song in missing { library.remove(song.videoId) }
        save()
    }

    /// Files no download owns (see `OfflineLibrary.strayFiles`) are removed.
    private func removeStrayFiles() {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.folder.path)) ?? []
        for name in library.strayFiles(names, listRead: !listUnread) {
            try? FileManager.default.removeItem(at: Self.folder.appendingPathComponent(name))
        }
    }

    private func prepareFolder() throws {
        var folder = Self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    private func save() {
        // Never over a list not read yet (`readListAgain` adds what changed meanwhile).
        if listUnread { return }
        if let data = try? JSONEncoder().encode(library) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
