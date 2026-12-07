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

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let problem, shelves.isEmpty {
                    LoadProblem(message: problem) { Task { await load() } }
                } else if shelves.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
                }
                recentlyPlayed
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
        // Again after signing in, when the shelves become the account's own.
        .task(id: player.state.loggedIn) { await load() }
    }

    /// The last songs played, each once; tapping one plays it with its radio.
    @ViewBuilder
    private var recentlyPlayed: some View {
        let recent = Mixes.recentlyPlayed(history: library.library.history, limit: 12)
        if !recent.isEmpty {
            SectionHeader(title: "Recently played") {
                NavigationLink("History", value: Route.history)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(recent) { item in
                        ItemCard(item: item, size: 110) { music.play(item, from: "Recently played") }
                    }
                }
            }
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
        if !radios.isEmpty || onRepeat.count >= 3 || rediscover.count >= 3 || timeMix != nil {
            SectionHeader("Made for you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    if let timeMix {
                        MixCard(title: timeMix.title, subtitle: "What you play around this time", artwork: timeMix.items.first?.artwork(size: 400)) {
                            music.shuffle(list: timeMix.items, name: timeMix.title)
                        }
                    }
                    if onRepeat.count >= 3 {
                        MixCard(title: "On repeat", subtitle: "\(onRepeat.count) songs you play most", artwork: onRepeat.first?.artwork(size: 400)) {
                            music.play(list: onRepeat, startingAt: 0, name: "On repeat")
                        }
                    }
                    ForEach(radios) { radio in
                        MixCard(title: radio.title, subtitle: radio.subtitle, artwork: radio.artwork(size: 400)) {
                            music.play(radio, from: radio.title)
                        }
                    }
                    if rediscover.count >= 3 {
                        MixCard(title: "Rediscover", subtitle: "Played before, not lately", artwork: rediscover.first?.artwork(size: 400)) {
                            music.shuffle(list: rediscover, name: "Rediscover")
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var yourPlaylists: some View {
        let local = library.library.playlists
        if !local.isEmpty || !savedPlaylists.isEmpty {
            SectionHeader("Your playlists")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(local) { playlist in
                        NavigationLink(value: Route.localPlaylist(playlist.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                Artwork(url: playlist.items.first?.artwork(size: 400), size: 120)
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
                Button("Play all") { music.play(list: shelf.items, startingAt: 0, name: shelf.title) }
            }
            ForEach(Array(shelf.items.prefix(4))) { item in
                ItemRow(item: item) { open(item) }
            }
        } else {
            SectionHeader(shelf.title)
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
    let action: () -> Void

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
                    }
                Text(title).font(.subheadline).lineLimit(1)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: 140, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
