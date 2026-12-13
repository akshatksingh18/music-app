import Foundation

/// A phone playlist deleted lately, kept so it can be restored (Spotify's Recover playlists).
public struct DeletedPlaylist: Codable, Hashable, Sendable, Identifiable {
    public var playlist: LocalPlaylist
    public var deleted: Date

    public var id: UUID { playlist.id }

    public init(playlist: LocalPlaylist, deleted: Date) {
        self.playlist = playlist
        self.deleted = deleted
    }

    /// When it goes for good.
    public var expires: Date { deleted.addingTimeInterval(LocalLibrary.deletedDays * 86_400) }

    /// Whole days left to restore it, at least 1 while it is kept.
    public func daysLeft(now: Date) -> Int {
        Swift.max(1, Int((expires.timeIntervalSince(now) / 86_400).rounded(.up)))
    }
}

extension LocalLibrary {
    /// How long a deleted playlist is kept, and how many at most.
    public static let deletedDays: Double = 30
    public static let deletedLimit = 30

    /// The deleted playlists still kept at `now`, newest first.
    public func recentlyDeleted(now: Date) -> [DeletedPlaylist] {
        deletedPlaylists.filter { $0.expires > now }
    }

    /// Keeps a deleted playlist to restore, newest first, dropping ones past their days or limit.
    mutating func keepDeleted(_ playlist: LocalPlaylist, at date: Date) {
        deletedPlaylists.removeAll { $0.id == playlist.id }
        deletedPlaylists.insert(DeletedPlaylist(playlist: playlist, deleted: date), at: 0)
        deletedPlaylists = Array(recentlyDeleted(now: date).prefix(Self.deletedLimit))
    }

    /// Puts a deleted playlist back in Library with everything it had (songs, cover, notes, folder,
    /// pin); false when it is no longer kept.
    @discardableResult
    public mutating func restoreDeleted(_ id: UUID) -> Bool {
        guard let index = deletedPlaylists.firstIndex(where: { $0.id == id }) else { return false }
        let entry = deletedPlaylists.remove(at: index)
        if !playlists.contains(where: { $0.id == id }) { playlists.append(entry.playlist) }
        return true
    }

    /// Deletes a kept playlist for good.
    public mutating func forgetDeleted(_ id: UUID) {
        deletedPlaylists.removeAll { $0.id == id }
    }
}
