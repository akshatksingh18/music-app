import MusicCore
import SwiftUI

/// An album or playlist from YouTube Music: artwork, title, Play and Shuffle, its tracks, and
/// the shelves YouTube Music puts under them.
struct CollectionView: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(LibraryStore.self) private var library
    @State private var page: CollectionPage?
    @State private var problem: String?
    @State private var find = ""

    /// Lists this long get a find field.
    private static let findFrom = 15

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let page {
                    header(page)
                    if page.tracks.count >= Self.findFrom {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                            TextField("Find in \(page.kind == .album ? "album" : "playlist")", text: $find)
                                .autocorrectionDisabled()
                                .submitLabel(.search)
                            if !find.isEmpty {
                                Button("Clear", systemImage: "xmark.circle.fill") { find = "" }
                                    .labelStyle(.iconOnly)
                                    .foregroundStyle(.secondary)
                                    .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                        .padding(.bottom, 8)
                    }
                    // Tapping a found song plays the whole list from it (its place in the list kept).
                    let shown = Array(page.tracks.enumerated()).filter { $0.element.matches(find) }
                    ForEach(shown, id: \.offset) { index, track in
                        TrackRow(
                            track: track, number: page.kind == .album ? index + 1 : nil,
                            isCurrent: track.videoId != nil && track.videoId == player.state.videoId
                        ) { music.play(track: index, of: page, browseId: item.browseId) }
                    }
                    if page.tracks.isEmpty {
                        Text("This list has no songs to show.").foregroundStyle(.secondary).padding(.vertical, 30)
                    } else if shown.isEmpty {
                        Text("No songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                    ForEach(page.more) { ShelfView(shelf: $0) }
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(page?.title ?? item.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let page, let browseId = item.browseId {
                let entry = page.listItem(browseId: browseId)
                let saved = library.isSaved(entry)
                ToolbarItem(placement: .topBarTrailing) {
                    Button(saved ? "Remove from Library" : "Save to Library", systemImage: saved ? "checkmark.circle.fill" : "plus.circle") {
                        library.toggleSaved(entry)
                    }
                    .tint(saved ? Color.appAccent : Color.primary)
                    .sensoryFeedback(.selection, trigger: saved)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") { ItemActions(item: playable) }
            }
        }
        .task { if page == nil { await load() } }
    }

    /// The list as one item, for its menu.
    private var playable: MediaItem {
        var list = item
        if let page {
            list.playlistId = page.playlistId ?? list.playlistId
            list.thumbnail = page.thumbnail ?? list.thumbnail
        }
        return list
    }

    private func header(_ page: CollectionPage) -> some View {
        VStack(spacing: 10) {
            Artwork(url: MediaItem(kind: .album, title: "", thumbnail: page.thumbnail).artwork(size: 600), size: 220, corner: 10)
            Text(page.title).font(.title2.bold()).multilineTextAlignment(.center)
            if !page.artist.isEmpty {
                if let artistId = page.artistId {
                    Button(page.artist) {
                        screens.open(.artist(MediaItem(kind: .artist, title: page.artist, browseId: artistId)))
                    }
                    .font(.headline)
                    .foregroundStyle(Color.appAccent)
                } else {
                    Text(page.artist).font(.headline).foregroundStyle(.secondary)
                }
            }
            let plays = page.kind == .album ? library.library.plays(ofAlbum: page.title, artist: page.artist, id: item.browseId) : 0
            Text([page.subtitle, page.detail, plays > 0 ? "you played it \(plays)×" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            HStack(spacing: 10) {
                Button("Play", systemImage: "play.fill") { music.play(track: 0, of: page, browseId: item.browseId) }
                    .buttonStyle(.borderedProminent)
                Button("Shuffle", systemImage: "shuffle") {
                    music.shuffle(list: page.tracks, name: page.title, source: item.browseId.map { page.listItem(browseId: $0) })
                }
                .buttonStyle(.bordered)
                DownloadButton(tracks: music.downloadTracks(of: page))
            }
            .disabled(page.tracks.isEmpty)
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private func load() async {
        guard let browseId = item.browseId else {
            problem = "This list has no page on YouTube Music."
            return
        }
        do {
            var loaded = try await music.collection(browseId)
            page = loaded
            problem = nil
            // A long playlist's other tracks follow, so the list, Shuffle and Download have them all.
            while loaded.continuation != nil, loaded.tracks.count < 5_000, !Task.isCancelled {
                let before = loaded.tracks.count
                try await music.loadRest(of: &loaded, limit: before + 1)
                page = loaded
                if loaded.tracks.count == before { break }
            }
        } catch {
            if page == nil { problem = "This list did not load: \(PlayerController.describe(error))" }
        }
    }
}

/// One track of an album or playlist: number (albums) or artwork, title, artist, length, menu.
private struct TrackRow: View {
    let track: MediaItem
    let number: Int?
    let isCurrent: Bool
    let action: () -> Void
    @Environment(PlayerController.self) private var player

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    if let number {
                        Text("\(number)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 24)
                    } else {
                        Artwork(url: track.thumbnail, size: 44, corner: 5)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title).lineLimit(1).foregroundStyle(isCurrent ? Color.appAccent : .primary)
                        HStack(spacing: 4) {
                            DownloadMark(videoId: track.videoId)
                            Text(track.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if let duration = track.duration {
                        Text(formatTime(duration)).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                ItemActions(item: track)
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 32, height: 40)
            }
            .accessibilityLabel("More for \(track.title)")
        }
        .padding(.vertical, 4)
        .opacity(!player.canStream && !player.downloads.contains(track.videoId) ? 0.4 : 1)
        .contextMenu { ItemActions(item: track) }
    }
}

/// An artist from YouTube Music: photo, Shuffle and Mix, top songs, albums, singles, videos
/// and similar artists.
struct ArtistView: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @State private var page: ArtistPage?
    @State private var problem: String?
    @State private var showAllLiked = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let page {
                    header(page)
                    ForEach(page.shelves) { shelf in
                        if shelf.title == "Top songs" {
                            SectionHeader(title: "Top songs") {
                                if let songs = page.songsBrowseId {
                                    Button("All") {
                                        screens.open(.collection(MediaItem(kind: .playlist, title: "\(page.name): songs", browseId: songs)))
                                    }
                                }
                            }
                            ForEach(Array(shelf.items.prefix(5).enumerated()), id: \.offset) { index, song in
                                ItemRow(item: song, isCurrent: false) {
                                    music.play(list: shelf.items, startingAt: index, name: "\(page.name): top songs")
                                }
                            }
                        } else {
                            ShelfView(shelf: shelf)
                        }
                    }
                    likedSongs(page)
                    yourPlays(page)
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(page?.name ?? item.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if page == nil { await load() } }
    }

    /// The artist's songs Akshat liked: tap one to play them from it, Shuffle, and Show all past five.
    @ViewBuilder
    private func likedSongs(_ page: ArtistPage) -> some View {
        let songs = library.library.playable(library.library.likedSongs(byArtist: page.name, id: item.browseId))
        if !songs.isEmpty {
            let name = "\(page.name): your liked songs"
            SectionHeader(title: "Your liked songs") {
                HStack(spacing: 16) {
                    DownloadButton(tracks: songs)
                    Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: songs, name: name) }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel("Shuffle your liked songs by \(page.name)")
                }
            }
            ForEach(Array(songs.prefix(showAllLiked ? songs.count : 5).enumerated()), id: \.offset) { index, song in
                ItemRow(item: song, isCurrent: false) { music.play(list: songs, startingAt: index, name: name) }
            }
            if songs.count > 5, !showAllLiked {
                Button("Show all \(songs.count)") { showAllLiked = true }
                    .font(.subheadline)
                    .padding(.vertical, 8)
            }
        }
    }

    /// The artist's songs Akshat plays most (every month kept), and how often and since when.
    @ViewBuilder
    private func yourPlays(_ page: ArtistPage) -> some View {
        let listening = library.library.listening(toArtist: page.name, id: item.browseId)
        if !listening.isEmpty {
            let songs = library.library.playable(listening.songs.map(\.item).filter { $0.videoId != nil })
            if songs.count >= 2 {
                let name = "\(page.name): you play most"
                SectionHeader(title: "You play most") {
                    Button("Play", systemImage: "play.fill") { music.play(list: songs, startingAt: 0, name: name) }
                        .labelStyle(.iconOnly)
                        .accessibilityLabel("Play the songs by \(page.name) you play most")
                }
                ForEach(Array(songs.prefix(5).enumerated()), id: \.offset) { index, song in
                    ItemRow(item: song, isCurrent: false) { music.play(list: songs, startingAt: index, name: name) }
                }
            }
            let since = listening.firstMonth.map { " since \(MonthSummary(month: $0).title)" } ?? ""
            Text("You played \(page.name) \(listening.plays) time\(listening.plays == 1 ? "" : "s")\(since).")
                .font(.footnote).foregroundStyle(.secondary).padding(.top, 20)
        }
    }

    private func header(_ page: ArtistPage) -> some View {
        VStack(spacing: 10) {
            Artwork(url: MediaItem(kind: .artist, title: "", thumbnail: page.thumbnail).artwork(size: 600), size: 180, circle: true)
            Text(page.name).font(.largeTitle.bold()).multilineTextAlignment(.center)
            if !page.detail.isEmpty {
                Text(page.detail).font(.caption).foregroundStyle(.secondary)
            }
            HStack(spacing: 10) {
                if let shuffle = page.shuffle {
                    Button("Shuffle", systemImage: "shuffle") { music.play(shuffle, from: "\(page.name): shuffle") }
                        .buttonStyle(.borderedProminent)
                }
                if let radio = page.radio {
                    Button("Mix", systemImage: "dot.radiowaves.left.and.right") { music.play(radio, from: "\(page.name) mix") }
                        .buttonStyle(.bordered)
                }
                if let browseId = item.browseId {
                    let following = library.isFollowing(browseId)
                    Button(following ? "Following" : "Follow", systemImage: following ? "checkmark" : "plus") {
                        library.toggleFollow(MediaItem(kind: .artist, title: page.name, thumbnail: page.thumbnail, browseId: browseId))
                    }
                    .buttonStyle(.bordered)
                    .tint(following ? Color.appAccent : Color.primary)
                    .sensoryFeedback(.selection, trigger: following)
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    private func load() async {
        guard let browseId = item.browseId else {
            problem = "This artist has no page on YouTube Music."
            return
        }
        do {
            page = try await music.artist(browseId)
            problem = nil
        } catch {
            problem = "This artist did not load: \(PlayerController.describe(error))"
        }
    }
}
