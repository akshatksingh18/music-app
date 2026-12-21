import Foundation

/// A catalogue list at the time Download was tapped. A phone playlist instead uses
/// its live membership. A file's album name alone cannot prove we have the album.
public struct OfflineGroup: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let kind: ItemKind
    public let ids: [String]
    public let completeList: Bool

    public init(id: String, title: String, kind: ItemKind, ids: [String], completeList: Bool = true) {
        self.id = id
        self.title = title
        self.kind = kind
        var seen = Set<String>()
        self.ids = ids.filter { seen.insert($0).inserted }
        self.completeList = completeList
    }

    public func ready(in available: Set<String>) -> [String] { ids.filter(available.contains) }
    public func complete(in available: Set<String>) -> Bool {
        completeList && !ids.isEmpty && ids.allSatisfy(available.contains)
    }
}

extension LocalLibrary {
    /// Album tags from older individual files are useful groups, but never
    /// presented as known-complete albums. Count each audio file once per group.
    public func offlineGroups(_ files: [SavedSong], collections: [OfflineGroup],
                              onRepeat: [MediaItem]) -> [OfflineGroup] {
        let available = Set(files.map(\.videoId))
        var groups = [OfflineGroup(id: Self.likedListId, title: "Liked songs", kind: .playlist, ids: liked.compactMap(\.videoId))]
        groups += orderedPlaylists.map { list in
            OfflineGroup(id: Self.phoneListId(list.id), title: list.name, kind: .playlist, ids: list.items.compactMap(\.videoId))
        }
        if !onRepeat.isEmpty {
            groups.append(OfflineGroup(id: Mixes.onRepeatListId, title: "On repeat", kind: .playlist, ids: onRepeat.compactMap(\.videoId)))
        }
        groups += collections
        let inAlbums = Set(collections.filter { $0.kind == .album }.flatMap(\.ids))
        let tagged = files.filter { !$0.album.isEmpty && !inAlbums.contains($0.videoId) }
        let albums = Dictionary(grouping: tagged) { $0.album + " · " + $0.artist }
        for key in albums.keys.sorted() {
            guard let tracks = albums[key], tracks.count > 1 else { continue }
            groups.append(OfflineGroup(id: "tags:" + key, title: key, kind: .album,
                                       ids: tracks.map(\.videoId), completeList: false))
        }
        return groups.filter { $0.ids.contains(where: available.contains) }
    }
}
