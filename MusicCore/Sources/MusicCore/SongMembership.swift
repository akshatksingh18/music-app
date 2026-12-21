import Foundation

/// One draft per sheet. Only explicit changes are applied, so a sync or a Shortcut
/// changing another list while the sheet is open isn't undone.
public struct SongMembership: Equatable, Sendable {
    public var liked: Bool
    public var playlists: Set<UUID>

    public init(_ item: MediaItem, in library: LocalLibrary) {
        liked = library.liked.contains { $0.videoId == item.videoId }
        playlists = Set(library.playlists.compactMap { list in
            list.items.contains { $0.videoId == item.videoId } ? list.id : nil
        })
    }

    public var saved: Bool { liked || !playlists.isEmpty }
}

/// Undo only this song. Restoring the entire library could lose plays recorded since Done.
public struct SongEdit: Sendable {
    fileprivate let videoId: String
    fileprivate var removed: [LibraryChange] = []
    fileprivate var added: Set<UUID> = []
    fileprivate var newLike = false
    fileprivate var created: LocalPlaylist?

    public var changed: Bool { newLike || !added.isEmpty || !removed.isEmpty }
}

extension LocalLibrary {
    public mutating func applyMembership(_ item: MediaItem, from original: SongMembership,
                                         to draft: SongMembership, newName: String? = nil,
                                         likeAdds: Bool, at date: Date) -> SongEdit? {
        guard let videoId = item.videoId, item.isTrack else { return nil }
        let before = SongMembership(item, in: self)
        var edit = SongEdit(videoId: videoId)
        var additions = draft.playlists.subtracting(original.playlists)
        var createdID: UUID?
        if let name = newName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            let id = createPlaylist(named: name, at: date)
            createdID = id
            additions.insert(id)
        }
        for id in additions { add(item, toPlaylist: id, at: date) }
        let shouldLike = draft.liked != original.liked ? draft.liked :
            (before.liked || (likeAdds && additions.contains { playlist($0, contains: videoId) }))
        if shouldLike && !before.liked {
            like([item])
            collectLikes([item], at: date)
        } else if !shouldLike && before.liked, let undo = unlike([videoId]) {
            edit.removed.append(undo)
        }
        // An explicit removal wins over automatic collection.
        for id in original.playlists.subtracting(draft.playlists) {
            if let undo = removeUndoably(videoId, fromPlaylist: id, at: date) { edit.removed.append(undo) }
        }
        let after = SongMembership(item, in: self)
        edit.added = after.playlists.subtracting(before.playlists)
        if let createdID { edit.created = playlists.first { $0.id == createdID } }
        edit.newLike = after.liked && !before.liked
        return edit.changed ? edit : nil
    }

    public mutating func undoMembership(_ edit: SongEdit, at date: Date) {
        if edit.newLike { _ = unlike([edit.videoId]) }
        // A subsequent rename, privacy change or new track means the playlist should stay.
        if let created = edit.created, let index = playlists.firstIndex(of: created) {
            playlists.remove(at: index)
        }
        for id in edit.added { remove(edit.videoId, fromPlaylist: id, at: date) }
        for change in edit.removed { undo(change, at: date) }
    }
}
