import MusicCore
import SwiftUI

/// All results in one list (Spotify's): the artist with Follow, their playlists as covers, then
/// songs, albums and more mixed, each row naming what it is.
struct SearchResultList: View {
    let results: SearchResults
    let query: String
    /// Told of each result opened, for Recent searches.
    let opened: (MediaItem) -> Void
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @Environment(LibraryStore.self) private var library

    /// The artist first, when the search is for one.
    private var artist: MediaItem? {
        if let top = results.top, top.kind == .artist { return top }
        guard let first = results.artists.first, results.top == nil || first.title.localizedCaseInsensitiveCompare(query) == .orderedSame else { return nil }
        return first
    }

    /// The top result, then a few of each kind in turn, songs leading.
    private var mixed: [MediaItem] {
        var list: [MediaItem] = []
        if let top = results.top, top.kind != .artist { list.append(top) }
        list += results.songs.prefix(4)
        list += results.albums.prefix(3)
        list += results.songs.dropFirst(4)
        list += results.videos.prefix(3)
        if artist == nil { list += results.playlists.prefix(3) }
        list += results.albums.dropFirst(3).prefix(3)
        let first = artist?.id
        list += results.artists.filter { $0.id != first }.prefix(3)
        var seen = Set<String>()
        return list.filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        if let artist {
            HStack(spacing: 0) {
                ItemRow(item: artist, showsMore: false) { open(artist) }
                if artist.browseId != nil { FollowChip(artist: artist) }
                SongMoreButton(item: artist)
            }
            .padding(.top, 8)
            if !results.playlists.isEmpty {
                Text("Featuring \(artist.title)").font(.body.bold()).padding(.top, 12).padding(.bottom, 10)
                SideShelf {
                    ForEach(results.playlists) { item in
                        ItemCard(item: item, size: 113, showsSubtitle: false) { open(item) }
                    }
                }
                .padding(.bottom, 12)
            }
        }
        ForEach(mixed) { item in
            ItemRow(item: item, namesKind: true, savesSong: item.isTrack) { open(item) }
        }
    }

    private func open(_ item: MediaItem) {
        opened(item)
        screens.openOrPlay(item, music)
    }
}

/// Follow as an outlined chip (Spotify's).
struct FollowChip: View {
    let artist: MediaItem
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let following = library.isFollowing(artist.browseId)
        Button { library.toggleFollow(artist) } label: {
            Text(following ? "Following" : "Follow")
                .font(.footnote.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .overlay { Capsule().strokeBorder(Color.white.opacity(0.45)) }
                .contentShape(Capsule().inset(by: -6))
        }
        .buttonStyle(.tap)
        .sensoryFeedback(.impact(weight: .light), trigger: following)
    }
}
