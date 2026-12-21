import Foundation

extension LibrarySearchResults {
    public func matching(_ filter: SearchFilter, offline: Bool, downloaded: Set<String>) -> Self {
        var found = self
        if filter != .all && filter != .playlists {
            found.playlists = []
            found.smartPlaylists = []
        }
        found.lists = lists.filter { item in
            !offline && (filter == .all || (filter == .albums && item.kind == .album)
                        || (filter == .artists && item.kind == .artist)
                        || (filter == .playlists && item.kind == .playlist))
        }
        if filter != .all && filter != .songs && filter != .videos {
            found.songs = []
        } else {
            let tracks = songs.filter { filter == .all || (filter == .videos ? $0.kind == .video : $0.kind != .video) }
            found.songs = offline ? tracks.filter { downloaded.contains($0.id) } :
                Array(tracks.prefix(filter == .all ? 4 : 50))
        }
        return found
    }

    public var displayedIDs: Set<String> { Set((songs + lists).map(\.id)) }
}

extension SearchResults {
    public static func unique(_ items: [MediaItem], excluding local: Set<String>) -> [MediaItem] {
        var seen = local
        return items.filter { seen.insert($0.id).inserted }
    }

    /// Keep alternate recordings with different IDs, even if the titles match.
    public func excluding(_ local: Set<String>) -> Self {
        var seen = local
        func fresh(_ item: MediaItem) -> Bool { seen.insert(item.id).inserted }
        var result = self
        if let top, !fresh(top) { result.top = nil }
        result.songs = songs.filter(fresh)
        result.albums = albums.filter(fresh)
        result.playlists = playlists.filter(fresh)
        result.artists = artists.filter(fresh)
        result.videos = videos.filter(fresh)
        return result
    }
}
