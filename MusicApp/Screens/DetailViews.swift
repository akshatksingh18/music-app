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
    @State private var scrolled = false

    /// Lists this long get a find field.
    private static let findFrom = 15

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let page {
                    header(page)
                    if page.tracks.count >= Self.findFrom {
                        FindField(prompt: "Find in \(page.kind == .album ? "album" : "playlist")", text: $find)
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
        .artworkTint(page.flatMap { MediaItem(kind: .album, title: "", thumbnail: $0.thumbnail).artwork(size: 600) })
        .listTitleBar(page?.title ?? item.title, after: 300, scrolled: $scrolled, play: page.map { page in
            return { music.play(track: 0, of: page, browseId: item.browseId) }
        })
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

    /// Spotify's list header: big centred artwork, the title and artist on the left, then
    /// download, save and more on the left and shuffle with a big play button on the right.
    private func header(_ page: CollectionPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Artwork(url: MediaItem(kind: .album, title: "", thumbnail: page.thumbnail).artwork(size: 600), size: 240, corner: 4)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 12)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
            Text(page.title).font(.title2.bold()).multilineTextAlignment(.leading)
            if !page.artist.isEmpty {
                if let artistId = page.artistId {
                    Button(page.artist) {
                        screens.open(.artist(MediaItem(kind: .artist, title: page.artist, browseId: artistId)))
                    }
                    .font(.subheadline.bold())
                    .foregroundStyle(Color.primary)
                    .buttonStyle(.tap)
                } else {
                    Text(page.artist).font(.subheadline.bold())
                }
            }
            let plays = page.kind == .album ? library.library.plays(ofAlbum: page.title, artist: page.artist, id: item.browseId) : 0
            Text([page.subtitle, page.detail, plays > 0 ? "you played it \(plays)×" : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 18) {
                DownloadButton(tracks: music.downloadTracks(of: page), collection: item.browseId.map {
                    OfflineGroup(id: $0, title: page.title, kind: page.kind,
                                 ids: page.tracks.compactMap(\.videoId), completeList: page.continuation == nil)
                })
                if let browseId = item.browseId {
                    let entry = page.listItem(browseId: browseId)
                    let saved = library.isSaved(entry)
                    Button(saved ? "Remove from Library" : "Save to Library", systemImage: saved ? "checkmark.circle.fill" : "plus.circle") {
                        library.toggleSaved(entry)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(saved ? Color.appAccent : Color.secondary)
                    .buttonStyle(.tap)
                    .sensoryFeedback(.selection, trigger: saved)
                }
                Menu { ItemActions(item: playable) } label: {
                    Label("More", systemImage: "ellipsis").labelStyle(.iconOnly).font(.title2)
                        .frame(minWidth: 30, minHeight: 44).contentShape(TapArea())
                }
                .foregroundStyle(Color.secondary)
                Spacer()
                Button("Shuffle", systemImage: "shuffle") {
                    music.shuffle(list: page.tracks, name: page.title, source: item.browseId.map { page.listItem(browseId: $0) })
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(Color.appAccent)
                .buttonStyle(.tap)
                PlayCircleButton { music.play(track: 0, of: page, browseId: item.browseId) }
            }
            .disabled(page.tracks.isEmpty)
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
                        Artwork(url: track.thumbnail, size: 48, corner: 4)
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
            .buttonStyle(.tap)
            SongMoreButton(item: track)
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
    @State private var scrolled = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let page {
                    header(page)
                    ForEach(page.shelves) { shelf in
                        if shelf.title == "Top songs" {
                            SectionHeader(title: "Popular") {
                                if let songs = page.songsBrowseId {
                                    Button("All") {
                                        screens.open(.collection(MediaItem(kind: .playlist, title: "\(page.name): songs", browseId: songs)))
                                    }
                                }
                            }
                            ForEach(Array(shelf.items.prefix(5).enumerated()), id: \.offset) { index, song in
                                HStack(spacing: 8) {
                                    Text("\(index + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                                        .frame(width: 20).accessibilityHidden(true)
                                    ItemRow(item: song, isCurrent: false) {
                                        music.play(list: shelf.items, startingAt: index, name: "\(page.name): top songs")
                                    }
                                }
                            }
                        } else {
                            ShelfView(shelf: shelf)
                        }
                    }
                    likedSongs(page)
                    yourPlays(page)
                    if !page.about.isEmpty {
                        SectionHeader("About")
                        ArtistAboutCard(name: page.name, detail: page.detail, about: page.about, thumbnail: page.thumbnail)
                    }
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }.padding(.top, 100)
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 180)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .artworkTint(page.flatMap { MediaItem(kind: .artist, title: "", thumbnail: $0.thumbnail).artwork(size: 600) })
        // The picture runs to the top of the screen, under the bar.
        .ignoresSafeArea(.container, edges: .top)
        // Until the name has scrolled away the bar shows nothing over the picture.
        .toolbarBackgroundVisibility(scrolled ? .automatic : .hidden, for: .navigationBar)
        .scrollEdgeEffectHidden(!scrolled, for: .top)
        .listTitleBar(page?.name ?? item.title, after: 270, scrolled: $scrolled, play: page?.shuffle.map { shuffle in
            return { music.play(shuffle, from: "\(page?.name ?? item.title): shuffle") }
        })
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
                        .buttonStyle(.tap)
                        .accessibilityLabel("Shuffle your liked songs by \(page.name)")
                }
            }
            ForEach(Array(songs.prefix(showAllLiked ? songs.count : 5).enumerated()), id: \.offset) { index, song in
                ItemRow(item: song, isCurrent: false) { music.play(list: songs, startingAt: index, name: name) }
            }
            if songs.count > 5, !showAllLiked {
                ShowAllButton(count: songs.count) { showAllLiked = true }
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
                        .buttonStyle(.tap)
                        .accessibilityLabel("Play the songs by \(page.name) you play most")
                }
                ForEach(Array(songs.prefix(5).enumerated()), id: \.offset) { index, song in
                    ItemRow(item: song, isCurrent: false) { music.play(list: songs, startingAt: index, name: name) }
                }
            }
            let since = listening.firstMonth.map { " since \(MonthSummary(month: $0).title)" } ?? ""
            let place = ListeningStats(history: library.library.history, days: 30, now: Date()).rank(ofArtist: page.name)
            VStack(alignment: .leading, spacing: 4) {
                Text("You played \(page.name) \(listening.plays) time\(listening.plays == 1 ? "" : "s")\(since).")
                if let place {
                    Text(place == 1 ? "Your top artist over the last 30 days." : "Your number \(place) artist over the last 30 days.")
                }
            }
            .font(.footnote).foregroundStyle(.secondary).padding(.top, 20)
        }
    }

    /// Spotify's and Apple Music's artist header: the picture across the page with the name over
    /// it, then Follow and the mix on the left and a big shuffle-play button on the right.
    private func header(_ page: ArtistPage) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .bottomLeading) {
                ArtworkFill(url: MediaItem(kind: .artist, title: "", thumbnail: page.thumbnail).artwork(size: 900))
                    .frame(height: 370)
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom)
                    }
                Text(page.name)
                    .font(.system(size: 46, weight: .heavy))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .padding(16)
            }
            .padding(.horizontal, -16)
            if !page.detail.isEmpty {
                Text(page.detail).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                if let browseId = item.browseId {
                    let following = library.isFollowing(browseId)
                    Button(following ? "Following" : "Follow", systemImage: following ? "checkmark" : "plus") {
                        library.toggleFollow(MediaItem(kind: .artist, title: page.name, thumbnail: page.thumbnail, browseId: browseId))
                    }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(following ? Color.appAccent : Color.primary)
                    .sensoryFeedback(.selection, trigger: following)
                }
                if let radio = page.radio {
                    Button("\(page.name) mix", systemImage: "dot.radiowaves.left.and.right") { music.play(radio, from: "\(page.name) mix") }
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .buttonStyle(.tap)
                }
                Spacer()
                if let shuffle = page.shuffle {
                    PlayCircleButton(label: "Shuffle \(page.name)") { music.play(shuffle, from: "\(page.name): shuffle") }
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 16)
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
