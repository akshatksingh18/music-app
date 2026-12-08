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
    /// too, as in Spotify.
    private(set) var keptLists: [String: Set<String>]

    /// The liked songs' IDs, kept longest when space runs out. Set by AppModel.
    @ObservationIgnored var likedIds: () -> Set<String> = { [] }
    /// The song playing, never deleted to make room.
    @ObservationIgnored var playingId: () -> String? = { nil }
    @ObservationIgnored var log: ((String) -> Void)?

    private static let key = "downloads"
    private static let limitKey = "downloadsLimitMB"
    private static let listsKey = "downloadedLists"
    /// Downloading pauses below this much free space on the phone.
    static let minimumFreeBytes: Int64 = 1_000_000_000

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode(OfflineLibrary.self, from: data) {
            library = saved
        } else {
            library = OfflineLibrary()
        }
        let limit = UserDefaults.standard.integer(forKey: Self.limitKey)
        limitMB = limit > 0 ? limit : OfflineLibrary.defaultLimitMB
        let lists = UserDefaults.standard.dictionary(forKey: Self.listsKey) as? [String: [String]] ?? [:]
        keptLists = lists.mapValues { Set($0) }
        dropMissingFiles()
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
            if manager.fileExists(atPath: target.path) { try manager.removeItem(at: target) }
            try manager.moveItem(at: file, to: target)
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
        guard url.scheme == "https" else { return }
        let target = Self.folder.appendingPathComponent("\(videoId).jpg")
        Task {
            guard let (data, response) = try? await URLSession.shared.data(from: url),
                  (response as? HTTPURLResponse)?.statusCode == 200, !data.isEmpty else { return }
            try? data.write(to: target, options: .atomic)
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

    func isKept(_ listId: String?) -> Bool { listId.map { keptLists[$0] != nil } ?? false }

    /// Download pressed on a whole list: its songs now are known, later ones download too.
    func keepList(_ listId: String, songs: [String]) {
        keptLists[listId] = Set(songs)
        saveLists()
    }

    func dropList(_ listId: String) {
        guard keptLists.removeValue(forKey: listId) != nil else { return }
        saveLists()
    }

    /// The songs added to a kept list since it was last looked at (not ones whose download was
    /// removed by hand, which stay removed).
    func addedSongs(to listId: String, now songs: [String]) -> Set<String> {
        guard let known = keptLists[listId] else { return [] }
        let current = Set(songs)
        guard current != known else { return [] }
        keptLists[listId] = current
        saveLists()
        return current.subtracting(known)
    }

    private func saveLists() {
        UserDefaults.standard.set(keptLists.mapValues { Array($0) }, forKey: Self.listsKey)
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
        keptLists = [:]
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

    private func prepareFolder() throws {
        var folder = Self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(library) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
