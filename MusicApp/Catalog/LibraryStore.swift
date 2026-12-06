import Foundation
import MusicCore
import Observation

/// The phone's own library (likes, playlists, history, recent searches), saved as one JSON file
/// in Application Support. Nothing here is sent anywhere.
@MainActor
@Observable
final class LibraryStore {
    private(set) var library: LocalLibrary

    @ObservationIgnored private let fileURL: URL

    init() {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        fileURL = folder.appendingPathComponent("library.json")
        if let data = try? Data(contentsOf: fileURL), let saved = try? JSONDecoder().decode(LocalLibrary.self, from: data) {
            library = saved
        } else {
            library = LocalLibrary()
        }
    }

    func isLiked(_ videoId: String?) -> Bool { library.isLiked(videoId) }

    func toggleLike(_ item: MediaItem) {
        library.toggleLike(item)
        save()
    }

    func recordPlay(_ item: MediaItem) {
        library.recordPlay(item, at: Date())
        save()
    }

    func recordSearch(_ query: String) {
        library.recordSearch(query)
        save()
    }

    func clearRecentSearches() {
        library.recentSearches = []
        save()
    }

    @discardableResult
    func createPlaylist(named name: String) -> UUID {
        let id = library.createPlaylist(named: name, at: Date())
        save()
        return id
    }

    func add(_ item: MediaItem, toPlaylist id: UUID) {
        library.add(item, toPlaylist: id, at: Date())
        save()
    }

    func removeItems(at offsets: IndexSet, fromPlaylist id: UUID) {
        library.removeItems(at: offsets, fromPlaylist: id, at: Date())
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
        library.deletePlaylist(id)
        save()
    }

    func playlist(_ id: UUID) -> LocalPlaylist? {
        library.playlists.first { $0.id == id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(library) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
