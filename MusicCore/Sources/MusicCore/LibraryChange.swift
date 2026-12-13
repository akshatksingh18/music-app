import Foundation

/// A change to the phone library that Undo can take back: unliking songs, taking songs out of
/// a playlist, deleting a playlist, hiding or snoozing a song. Each remembers where things were, and undoing puts back only
/// what is still missing, so plays and other changes made since are kept.
public enum LibraryChange: Equatable, Sendable {
    /// Songs unliked, with their places in liked songs (newest first).
    case unliked([Placed])
    /// Songs taken out of a playlist, with their places in it.
    case removedFromPlaylist(UUID, [Placed])
    /// A playlist deleted, with its place in the list of playlists.
    case deletedPlaylist(LocalPlaylist, at: Int)
    /// A song hidden (Never play this song), by its video ID.
    case hid(String)
    /// A song snoozed, by its video ID.
    case snoozed(String)

    public struct Placed: Equatable, Sendable {
        public var item: MediaItem
        public var index: Int
        public init(item: MediaItem, index: Int) {
            self.item = item
            self.index = index
        }
    }
}

extension LocalLibrary {
    /// Unlikes songs and returns how to undo it (nil when none was liked).
    public mutating func unlike(_ videoIds: Set<String>) -> LibraryChange? {
        let placed = liked.enumerated().filter { $0.element.videoId.map(videoIds.contains) ?? false }
            .map { LibraryChange.Placed(item: $0.element, index: $0.offset) }
        guard !placed.isEmpty else { return nil }
        liked.removeAll { $0.videoId.map(videoIds.contains) ?? false }
        return .unliked(placed)
    }

    /// Takes the songs at `offsets` out of a playlist and returns how to undo it.
    public mutating func removeUndoably(at offsets: IndexSet, fromPlaylist id: UUID, at date: Date) -> LibraryChange? {
        guard let list = playlists.firstIndex(where: { $0.id == id }) else { return nil }
        let items = playlists[list].items
        let placed = offsets.sorted().filter(items.indices.contains).map { LibraryChange.Placed(item: items[$0], index: $0) }
        guard !placed.isEmpty else { return nil }
        removeItems(at: offsets, fromPlaylist: id, at: date)
        return .removedFromPlaylist(id, placed)
    }

    /// Takes a song out of a playlist by its ID and returns how to undo it.
    public mutating func removeUndoably(_ videoId: String, fromPlaylist id: UUID, at date: Date) -> LibraryChange? {
        guard let list = playlists.firstIndex(where: { $0.id == id }) else { return nil }
        let offsets = IndexSet(playlists[list].items.indices.filter { playlists[list].items[$0].videoId == videoId })
        return removeUndoably(at: offsets, fromPlaylist: id, at: date)
    }

    /// Deletes a playlist and returns how to undo it.
    public mutating func deleteUndoably(_ id: UUID) -> LibraryChange? {
        guard let index = playlists.firstIndex(where: { $0.id == id }) else { return nil }
        let playlist = playlists[index]
        deletePlaylist(id)
        return .deletedPlaylist(playlist, at: index)
    }

    /// Puts back what a change removed, at its old places where they still exist; songs already
    /// back (liked again, added again) and a playlist that exists again are left alone.
    public mutating func undo(_ change: LibraryChange, at date: Date) {
        switch change {
        case .unliked(let placed):
            var known = Set(liked.compactMap(\.videoId))
            for entry in placed.sorted(by: { $0.index < $1.index }) where entry.item.videoId.map({ known.insert($0).inserted }) ?? false {
                liked.insert(entry.item, at: min(entry.index, liked.count))
            }
        case .removedFromPlaylist(let id, let placed):
            guard let list = playlists.firstIndex(where: { $0.id == id }) else { return }
            var known = Set(playlists[list].items.compactMap(\.videoId))
            for entry in placed.sorted(by: { $0.index < $1.index }) where entry.item.videoId.map({ known.insert($0).inserted }) ?? false {
                playlists[list].items.insert(entry.item, at: min(entry.index, playlists[list].items.count))
            }
            playlists[list].updated = date
        case .deletedPlaylist(let playlist, let index):
            forgetDeleted(playlist.id)
            guard !playlists.contains(where: { $0.id == playlist.id }) else { return }
            playlists.insert(playlist, at: min(index, playlists.count))
        case .hid(let videoId):
            hidden.removeAll { $0.videoId == videoId }
        case .snoozed(let videoId):
            unsnooze(videoId)
        }
    }
}
