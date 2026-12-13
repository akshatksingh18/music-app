import Foundation
import MusicCore

/// Organizing phone playlists: their switches, covers, pins, folders, combining and copies.
extension LibraryStore {
    /// Sets a playlist's description (empty removes it).
    func setAbout(_ text: String, ofPlaylist id: UUID) {
        update { $0.setAbout(text, ofPlaylist: id, at: Date()) }
    }

    /// Sets a song's note in a playlist (empty removes it).
    func setNote(_ text: String, forSong videoId: String, inPlaylist id: UUID) {
        update { $0.setNote(text, forSong: videoId, inPlaylist: id, at: Date()) }
    }

    /// Moves picked songs to the top or bottom of a playlist, with Undo (while its songs stay
    /// the same ones).
    func movePicked(_ offsets: IndexSet, inPlaylist id: UUID, toTop: Bool) {
        guard let before = playlist(id)?.items,
              update({ $0.movePicked(offsets, inPlaylist: id, toTop: toTop) }) else { return }
        let count = offsets.count
        notify("Moved \(count) song\(count == 1 ? "" : "s") to the \(toTop ? "top" : "bottom")") { [weak self] in
            self?.update { library in
                guard let index = library.playlists.firstIndex(where: { $0.id == id }),
                      Set(library.playlists[index].items.map(\.id)) == Set(before.map(\.id)) else { return }
                library.playlists[index].items = before
            }
        }
    }

    func setAddsToTop(_ on: Bool, ofPlaylist id: UUID) {
        update { $0.setAddsToTop(on, ofPlaylist: id) }
    }

    func setPlaysPrivate(_ on: Bool, ofPlaylist id: UUID) {
        update { $0.setPlaysPrivate(on, ofPlaylist: id) }
    }

    /// Add songs I like here too.
    func setCollectsLikes(_ on: Bool, ofPlaylist id: UUID) {
        update { $0.setCollectsLikes(on, ofPlaylist: id) }
    }

    /// Sets or removes (nil) a playlist's own cover photo.
    func setCover(_ data: Data?, ofPlaylist id: UUID) {
        update { $0.setCover(data, ofPlaylist: id, at: Date()) }
    }

    func togglePin(_ id: UUID) {
        update { $0.togglePin(id) }
    }

    /// Files a playlist in a folder (a new name makes one), or takes it out (nil).
    func move(playlist id: UUID, toFolder folder: String?) {
        update { $0.move(playlist: id, toFolder: folder) }
    }

    func renameFolder(_ old: String, to new: String) {
        update { $0.renameFolder(old, to: new) }
    }

    /// Removes a folder; its playlists stay in Library.
    func removeFolder(_ name: String) {
        update { $0.removeFolder(name) }
    }

    /// Pins an album, playlist or artist to the top of Library, or unpins it.
    func togglePinned(_ item: MediaItem) {
        update { $0.togglePinned(item) }
    }

    func movePins(from source: IndexSet, to destination: Int) {
        update { $0.movePins(from: source, to: destination) }
    }

    func unpin(at offsets: IndexSet) {
        update { $0.unpin(at: offsets) }
    }

    @discardableResult
    func combinePlaylists(_ first: UUID, with second: UUID) -> UUID? {
        update { $0.combinePlaylists(first, with: second, at: Date()) }
    }

    @discardableResult
    func duplicatePlaylist(_ id: UUID) -> UUID? {
        update { $0.duplicatePlaylist(id, at: Date()) }
    }
}
