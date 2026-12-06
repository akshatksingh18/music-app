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
        .refreshable { await load() }
        // Again after signing in, when the shelves become the account's own.
        .task(id: player.state.loggedIn) { await load() }
    }

    @ViewBuilder
    private var yourPlaylists: some View {
        let local = library.library.playlists
        if !local.isEmpty || !savedPlaylists.isEmpty {
            SectionHeader("Your playlists")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(local) { playlist in
                        NavigationLink(value: Route.playlist(playlist.id)) {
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
                        ItemCard(item: item, size: 120) { music.play(item) }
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
                        if item.kind == .artist {
                            NavigationLink(value: Route.artist(item.title)) {
                                ItemCard(item: item, size: 140) {}
                                    .allowsHitTesting(false)
                            }
                            .buttonStyle(.plain)
                        } else {
                            ItemCard(item: item, size: 140) { open(item) }
                        }
                    }
                }
            }
        }
    }

    private func open(_ item: MediaItem) {
        if item.isTrack, shelf.style == .rows, let index = shelf.items.firstIndex(of: item) {
            music.play(list: shelf.items, startingAt: index, name: shelf.title)
        } else {
            music.play(item)
        }
    }
}
