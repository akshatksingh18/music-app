import MusicCore
import SwiftUI

/// Home: YouTube Music's own home shelves for the signed-in account, then the playlists from
/// the phone and from the account's library.
struct HomeView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    @State private var shelves: [Shelf] = []
    @State private var savedPlaylists: [MediaItem] = []
    @State private var problem: String?
    /// When the shelves last loaded and for which sign-in state: coming back to Home reuses them.
    @State private var loaded: (at: Date, signedIn: Bool)?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !player.canStream {
                    // Offline (or offline mode): the downloads come first, in place of a spinner.
                    yourDownloads
                } else if let problem, shelves.isEmpty {
                    LoadProblem(message: problem) { Task { await load() } }
                } else if shelves.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
                }
                signInCard
                jumpBackIn
                recentlyPlayed
                yourWeek
                madeForYou
                if !music.releases.isEmpty {
                    ShelfView(shelf: Shelf(title: "New from artists you follow", items: music.releases, style: .cards))
                }
                ForEach(shelves) { shelf in
                    ShelfView(shelf: shelf)
                }
                yourPlaylists
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Home")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { screens.showSettings = true }
            }
        }
        .refreshable {
            await load()
            await music.loadReleases(force: true)
        }
        .task(id: library.library.followed.map(\.id)) { await music.loadReleases() }
        .task(id: player.canStream) { await music.loadDiscover() }
        // Again after signing in (the shelves become the account's own) or after half an hour;
        // not each time Home comes back into view.
        .task(id: player.state.loggedIn) {
            if let loaded, loaded.signedIn == player.state.loggedIn, Date().timeIntervalSince(loaded.at) < 1800, !shelves.isEmpty { return }
            await load()
        }
    }

    /// With no stream: what plays now, the songs on the phone.
    @ViewBuilder
    private var yourDownloads: some View {
        let items = player.downloads.items
        SectionHeader(title: "Your downloads") {
            if !items.isEmpty { NavigationLink("See all", value: Route.downloads) }
        }
        if items.isEmpty {
            Text("Nothing downloaded yet. Download songs, albums and playlists while online to play them here without a connection.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 12) {
                Button("Play", systemImage: "play.fill") { music.playDownloads() }
                    .buttonStyle(.borderedProminent)
                Button("Shuffle", systemImage: "shuffle") { music.playDownloads(shuffled: true) }
                    .buttonStyle(.bordered)
            }
            .tint(Color.appAccent)
            .padding(.bottom, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items.prefix(12)) { item in
                        ItemCard(item: item, size: 110) { music.playDownloads(startingWith: item.videoId) }
                    }
                }
            }
        }
    }

    /// Until the spare account signs in: what signing in adds, and the way to do it.
    @ViewBuilder
    private var signInCard: some View {
        if !player.state.loggedIn, !player.isLoading, player.loadError == nil {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.crop.circle.badge.plus").font(.title2).foregroundStyle(Color.appAccent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sign in to YouTube Music").font(.headline)
                    Text("With the spare account: Home becomes yours, and Library shows its saved albums and playlists. Likes and playlists in this app work without it.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Sign in") { screens.showPage = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 12)
        }
    }

    /// Up to six lists played lately, two to a row, the way Spotify opens Home.
    @ViewBuilder
    private var jumpBackIn: some View {
        let tiles = jumpBackInTiles
        if !tiles.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(tiles) { item in
                    Button { openList(item) } label: {
                        HStack(spacing: 8) {
                            tileArt(item)
                            Text(item.title).font(.footnote.bold()).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(height: 52)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 6))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 14)
        }
    }

    private var jumpBackInTiles: [MediaItem] {
        var tiles = library.library.jumpBackIn
        let liked = library.library.liked
        if !liked.isEmpty, !tiles.contains(where: { $0.browseId == LocalLibrary.likedListId }) {
            tiles.append(.likedList(liked.count))
        }
        return Array(tiles.prefix(6))
    }

    @ViewBuilder
    private func tileArt(_ item: MediaItem) -> some View {
        if item.browseId == LocalLibrary.likedListId {
            Image(systemName: "heart.fill").foregroundStyle(.white).frame(width: 52, height: 52).background(Color.appAccent)
                .accessibilityHidden(true)
        } else if let id = item.phonePlaylistId, let playlist = library.playlist(id) {
            PlaylistCover(items: playlist.items, cover: playlist.cover, size: 52)
        } else {
            Artwork(url: item.artwork(size: 200), size: 52, corner: 0, circle: false)
        }
    }

    private func openList(_ item: MediaItem) {
        if item.browseId == LocalLibrary.likedListId {
            screens.open(.liked)
        } else if let id = item.phonePlaylistId {
            screens.open(.localPlaylist(id))
        } else {
            screens.openOrPlay(item, music)
        }
    }

    /// The last songs played, each once; tapping one plays it with its radio.
    @ViewBuilder
    private var recentlyPlayed: some View {
        let recent = Mixes.recentlyPlayed(history: library.library.history, limit: 12)
        if !recent.isEmpty {
            SectionHeader("Recently played")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(recent) { item in
                        ItemCard(item: item, size: 110) { music.play(item, from: "Recently played") }
                    }
                }
            }
        }
    }

    /// The last seven days in one line (minutes against the week before, top artist); opens Stats.
    @ViewBuilder
    private var yourWeek: some View {
        let recap = WeeklyRecap(history: library.library.history, now: Date())
        if recap.plays > 0 {
            NavigationLink(value: Route.stats) {
                HStack(spacing: 12) {
                    IconTile(systemName: "chart.bar.fill", filled: true, tint: .appAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your week").font(.headline)
                        Text("\(recap.minutes) min"
                             + (recap.change.map { " (\($0.changeLabel))" } ?? "")
                             + (recap.topArtist.map { " · most \($0.name)" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .padding(.top, 20)
            }
            .buttonStyle(.plain)
        }
    }

    /// Lists made on the phone from what was played: a mix per top artist, On repeat, Rediscover.
    @ViewBuilder
    private var madeForYou: some View {
        let history = library.library.history
        let now = Date()
        let radios = Mixes.artistRadios(history: history, now: now)
        let onRepeat = Mixes.onRepeat(history: history, now: now)
        let rediscover = Mixes.rediscover(history: history, now: now)
        let timeMix = Mixes.forThisTime(history: history, now: now)
        let forgotten = library.library.playable(Mixes.forgotten(liked: library.library.liked, history: history, now: now))
        let yearAgo = library.library.yearAgo(now: now)
        let recentlyLiked = library.library.playable(Mixes.recentlyLiked(library.library.liked))
        let discover = library.library.playable(music.discover?.items ?? [])
        let yearAgoSongs = library.library.playable((yearAgo?.songs ?? []).map(\.item).filter { $0.videoId != nil })
        if !radios.isEmpty || onRepeat.count >= 3 || rediscover.count >= 3 || timeMix != nil || forgotten.count >= 5
            || yearAgoSongs.count >= 5 || recentlyLiked.count >= 5 || discover.count >= 5 {
            SectionHeader("Made for you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    if let timeMix {
                        MixCard(title: timeMix.title, subtitle: "What you play around this time", artwork: timeMix.items.first?.artwork(size: 400), items: timeMix.items) {
                            music.shuffle(list: timeMix.items, name: timeMix.title)
                        }
                    }
                    if onRepeat.count >= 3 {
                        MixCard(title: "On repeat", subtitle: "\(onRepeat.count) songs you play most", artwork: onRepeat.first?.artwork(size: 400), items: onRepeat) {
                            music.play(list: onRepeat, startingAt: 0, name: "On repeat")
                        }
                    }
                    if discover.count >= 5 {
                        MixCard(title: "Discover", subtitle: "\(discover.count) songs new to you, this week", artwork: discover.first?.artwork(size: 400), items: discover) {
                            music.play(list: discover, startingAt: 0, name: "Discover")
                        }
                    }
                    if recentlyLiked.count >= 5 {
                        MixCard(title: "Recently liked", subtitle: "Your \(recentlyLiked.count) newest likes", artwork: recentlyLiked.first?.artwork(size: 400), items: recentlyLiked) {
                            music.play(list: recentlyLiked, startingAt: 0, name: "Recently liked")
                        }
                    }
                    ForEach(radios) { radio in
                        MixCard(title: radio.title, subtitle: radio.subtitle, artwork: radio.artwork(size: 400)) {
                            music.play(radio, from: radio.title)
                        }
                    }
                    if rediscover.count >= 3 {
                        MixCard(title: "Rediscover", subtitle: "Played before, not lately", artwork: rediscover.first?.artwork(size: 400), items: rediscover) {
                            music.shuffle(list: rediscover, name: "Rediscover")
                        }
                    }
                    if yearAgoSongs.count >= 5, let month = yearAgo {
                        let title = "A year ago"
                        MixCard(title: title, subtitle: "Your top songs, \(month.title)", artwork: yearAgoSongs.first?.artwork(size: 400), items: yearAgoSongs) {
                            music.play(list: yearAgoSongs, startingAt: 0, name: title)
                        }
                    }
                    if forgotten.count >= 5 {
                        MixCard(title: "Forgotten favourites", subtitle: "Liked, not played lately", artwork: forgotten.first?.artwork(size: 400), items: forgotten) {
                            music.play(list: forgotten, startingAt: 0, name: "Forgotten favourites")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var yourPlaylists: some View {
        let local = library.library.orderedPlaylists
        if !local.isEmpty || !savedPlaylists.isEmpty {
            SectionHeader("Your playlists")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(local) { playlist in
                        NavigationLink(value: Route.localPlaylist(playlist.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                PlaylistCover(items: playlist.items, cover: playlist.cover, size: 120)
                                Text(playlist.name).font(.subheadline).lineLimit(1)
                                Text("\(playlist.items.count) songs").font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(width: 120, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(savedPlaylists) { item in
                        ItemCard(item: item, size: 120) { screens.openOrPlay(item, music) }
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            shelves = try await loadWithRetry { try await music.home() }
            problem = nil
            loaded = (Date(), player.state.loggedIn)
        } catch {
            problem = "YouTube Music did not load: \(PlayerController.describe(error))"
        }
        if player.state.loggedIn {
            savedPlaylists = (try? await music.libraryPlaylists()) ?? []
        }
    }
}

/// One shelf: rows for song lists (first four and Play all), cards for everything else.
struct ShelfView: View {
    let shelf: Shelf
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        if shelf.style == .rows {
            SectionHeader(title: shelf.title) {
                HStack(spacing: 16) {
                    if shelf.more != nil || shelf.items.count > 4 {
                        Button("See all") { screens.openAll(shelf) }
                    }
                    Button("Play all") { music.play(list: shelf.items, startingAt: 0, name: shelf.title) }
                }
            }
            ForEach(Array(shelf.items.prefix(4))) { item in
                ItemRow(item: item) { open(item) }
            }
        } else {
            SectionHeader(title: shelf.title) {
                if shelf.more != nil {
                    Button("See all") { screens.openAll(shelf) }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(shelf.items) { item in
                        ItemCard(item: item, size: 140) { open(item) }
                    }
                }
            }
        }
    }

    private func open(_ item: MediaItem) {
        if item.isTrack, shelf.style == .rows, let index = shelf.items.firstIndex(of: item) {
            music.play(list: shelf.items, startingAt: index, name: shelf.title)
        } else {
            screens.openOrPlay(item, music)
        }
    }
}

/// A list made on the phone: artwork with a play badge, title and what it is.
struct MixCard: View {
    let title: String
    let subtitle: String
    let artwork: URL?
    /// The mix's songs, when known: a long press offers shuffle, queue and save.
    var items: [MediaItem] = []
    let action: () -> Void
    @Environment(MusicService.self) private var music

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Artwork(url: artwork, size: 140)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "play.fill")
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .frame(width: 30, height: 30)
                            .background(Color.appAccent, in: Circle())
                            .padding(8)
                            .accessibilityHidden(true)
                    }
                Text(title).font(.subheadline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: 140, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !items.isEmpty {
                Button("Play", systemImage: "play.fill", action: action)
                Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: items, name: title) }
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    music.queue(songs: items, name: title, next: true)
                }
                Button("Add to queue", systemImage: "text.append") { music.queue(songs: items, name: title, next: false) }
                SaveAsPlaylistButton(name: title, items: items)
            }
        }
    }
}
