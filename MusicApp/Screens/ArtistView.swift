import MusicCore
import SwiftUI

/// An artist from YouTube Music: photo, Follow, Shuffle and Play, top songs, releases, videos and
/// similar artists.
struct ArtistView: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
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
                    if let songs = page.topSongs { popular(songs, page) }
                    ArtistReleases(shelves: page.releases)
                    ForEach(page.shelves.filter { !page.releases.contains($0) && $0.title != "Top songs" }) { shelf in
                        ShelfView(shelf: shelf.title == "Fans might also like" ? shelf.titled("Fans also like") : shelf)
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
        .listTitleBar(page?.name ?? item.title, after: 270, scrolled: $scrolled, source: PlaySource(list: page.map(artist)),
                      play: page.flatMap { self.play($0) })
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
                ItemRow(item: song) { music.play(list: songs, startingAt: index, name: name) }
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
                    ItemRow(item: song) { music.play(list: songs, startingAt: index, name: name) }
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

    /// Plays the top songs in order, or the artist's shuffle when it has none.
    private func play(_ page: ArtistPage) -> (() -> Void)? {
        if let songs = page.topSongs {
            return {
                music.play(list: songs.items, startingAt: 0, name: "\(page.name): top songs")
                music.noteSource(artist(page))
            }
        }
        return page.shuffle.map { shuffle in { play(shuffle, page, "shuffle") } }
    }

    /// The artist's own shuffle or mix, which the player's name for it leads back from.
    private func play(_ list: MediaItem, _ page: ArtistPage, _ what: String) {
        music.play(list, from: "\(page.name): \(what)")
        music.noteSource(artist(page))
    }

    private func artist(_ page: ArtistPage) -> MediaItem {
        MediaItem(kind: .artist, title: page.name, thumbnail: page.thumbnail, browseId: item.browseId)
    }

    @ViewBuilder
    private func popular(_ shelf: Shelf, _ page: ArtistPage) -> some View {
        SectionHeader(title: "Popular") {
            if let songs = page.songsBrowseId {
                Button("Show all") {
                    screens.open(.collection(MediaItem(kind: .playlist, title: "\(page.name): songs", browseId: songs)))
                }
            }
        }
        .padding(.top, -14)
        ForEach(Array(shelf.items.prefix(5).enumerated()), id: \.offset) { index, song in
            HStack(spacing: 12) {
                Text("\(index + 1)").font(.callout.monospacedDigit()).frame(width: 14).accessibilityHidden(true)
                ItemRow(item: song) {
                    music.play(list: shelf.items, startingAt: index, name: "\(page.name): top songs")
                    music.noteSource(artist(page))
                }
            }
        }
    }

    /// Spotify's artist header: the picture edge to edge with the name over it, then Follow and
    /// more on the left, shuffle and a big play button on the right.
    private func header(_ page: ArtistPage) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ArtworkFill(url: MediaItem(kind: .artist, title: "", thumbnail: page.thumbnail).artwork(size: 900))
                .frame(height: 350)
                .overlay {
                    LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.7), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .bottomLeading) {
                    Text(page.name)
                        .font(.system(size: 46, weight: .bold))
                        .tracking(-1.5)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                }
                .padding(.horizontal, -16)
            if !page.detail.isEmpty {
                Text(page.detail).font(.footnote).foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                PeekCover(url: page.topSongs?.items.first?.thumbnail ?? page.thumbnail)
                if item.browseId != nil {
                    let artist = self.artist(page)
                    FollowChip(artist: artist)
                    OptionsButton(OptionHead(artist)) {
                        if let radio = page.radio {
                            Button("\(page.name) mix", systemImage: "dot.radiowaves.left.and.right") {
                                music.play(radio, from: "\(page.name) mix")
                                music.noteSource(artist)
                            }
                        }
                        ItemActions(item: artist)
                    } label: { MoreLabel() }
                    .accessibilityLabel("More")
                }
                Spacer()
                if let shuffle = page.shuffle {
                    ShuffleButton(label: "Shuffle \(page.name)") { play(shuffle, page, "shuffle") }
                }
                if let play = self.play(page) {
                    PlayCircleButton(label: "Play \(page.name)", source: PlaySource(list: artist(page)), action: play)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// An artist's albums and singles in one list with chips (Spotify's Popular releases): large rows,
/// and Show all for the kind picked.
private struct ArtistReleases: View {
    let shelves: [Shelf]
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @State private var kind: String?

    var body: some View {
        let shown = shelves.first { $0.title == kind }
        if !shelves.isEmpty {
            SectionHeader(title: "Popular releases") {
                if let shelf = shown ?? (shelves.count == 1 ? shelves[0] : nil), shelf.more != nil || shelf.items.count > 4 {
                    Button("Show all") { screens.openAll(shelf) }
                }
            }
            if shelves.count > 1 {
                HStack(spacing: 8) {
                    FilterChip(title: "All", picked: shown == nil) { kind = nil }
                    ForEach(shelves) { shelf in
                        FilterChip(title: shelf.title, picked: kind == shelf.title) { kind = shelf.title }
                    }
                }
                .padding(.bottom, 8)
            }
            ForEach(items(shown), id: \.id) { release in
                HStack(spacing: 12) {
                    Button { screens.openOrPlay(release, music) } label: {
                        HStack(spacing: 12) {
                            Artwork(url: release.artwork(size: 300), size: 88, corner: 4)
                            VStack(alignment: .leading, spacing: 3) {
                                PlayingTitle(release).lineLimit(2).multilineTextAlignment(.leading)
                                HStack(spacing: 4) {
                                    ListDownloadMark(listId: release.browseId)
                                    Text(release.subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.tap)
                    SongMoreButton(item: release)
                }
                .frame(minHeight: 104)
                .holdOptions(release)
            }
        }
    }

    /// All: the first few of each kind, albums first.
    private func items(_ shown: Shelf?) -> [MediaItem] {
        if let shown { return Array(shown.items.prefix(6)) }
        return shelves.flatMap { $0.items.prefix(shelves.count == 1 ? 4 : 2) }
    }
}

private extension ArtistPage {
    var topSongs: Shelf? { shelves.first { $0.title == "Top songs" && !$0.items.isEmpty } }
    var releases: [Shelf] { shelves.filter { $0.title == "Albums" || $0.title.hasPrefix("Singles") || $0.title == "EPs" } }
}

private extension Shelf {
    func titled(_ title: String) -> Shelf {
        var shelf = self
        shelf.title = title
        return shelf
    }
}
