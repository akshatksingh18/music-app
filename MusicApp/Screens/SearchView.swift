import MusicCore
import SwiftUI

/// Search: recent searches and moods when empty; grouped results with filter chips.
struct SearchView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @AppStorage(LibraryStore.rememberSearchesKey) private var rememberSearches = true

    @State private var query = ""
    @State private var submitted = ""
    @State private var filter: SearchFilter = .all
    @State private var results: SearchResults?
    @State private var filtered: [MediaItem] = []
    @State private var moods: [MoodGroup] = []
    @State private var loading = false
    @State private var problem: String?
    @State private var suggestions = SearchSuggestions()
    @FocusState private var fieldFocused: Bool
    @Environment(PlayerController.self) private var player
    @State private var request = UUID()

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var typing: Bool { term != submitted }

    private var local: LibrarySearchResults {
        let files = player.downloads.songs
        let matching = files.filter {
            $0.title.localizedCaseInsensitiveContains(term) || $0.artist.localizedCaseInsensitiveContains(term)
                || $0.album.localizedCaseInsensitiveContains(term)
        }.map { player.downloads.item(of: $0) }
        return library.library.search(term, downloads: matching, songLimit: player.canStream && (typing || filter == .all) ? 4 : .max)
            .matching(typing ? .all : filter, offline: !player.canStream, downloaded: Set(files.map(\.videoId)))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                TabHeader(title: "Search") { EmptyView() }
                field
                if term.isEmpty {
                    recent
                    if player.canStream { moodGrid } else { offlineNotice(empty: false) }
                } else {
                    let shortcut = typing || filter == .all ? ListeningShortcut.match(term) : nil
                    if let shortcut { SearchQuickLink(shortcut: shortcut) { fieldFocused = false } }
                    let hits = local
                    if !typing { chips }
                    onThisPhone(hits)
                    if !player.canStream {
                        offlineNotice(empty: hits.isEmpty && shortcut == nil)
                    } else if typing {
                        suggestionList(hits)
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
                    } else if let problem {
                        LoadProblem(message: problem) { retry() }
                    } else if filter == .all, let results {
                        allResults(results.excluding(hits.displayedIDs), hasLocal: !hits.isEmpty || shortcut != nil)
                    } else {
                        let displayed = hits.displayedIDs
                        let remaining = SearchResults.unique(filtered, excluding: displayed)
                        if remaining.isEmpty && hits.isEmpty { Text("No matches.").padding(.vertical, 30) }
                        ForEach(remaining) { item in row(item, in: remaining) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .resetsOnRetap(.search) {
            query = ""
            submitted = ""
            filter = .all
            retry()
            fieldFocused = true
        }
        .onAppear { if screens.tab == .search && term.isEmpty { fieldFocused = true } }
        .onDisappear { fieldFocused = false }
        .scrollDismissesKeyboard(.immediately)
        // Spotify's top: the Settings gear and the title, no title bar.
        .navigationTitle("Search")
        .toolbar(.hidden, for: .navigationBar)
        .task(id: player.canStream) {
            if player.canStream, moods.isEmpty { moods = (try? await loadWithRetry { try await music.moods() }) ?? [] }
        }
        .onChange(of: player.canStream) { _, _ in retry() }
        .onChange(of: query) { _, _ in
            if typing {
                filter = .all
                submitted = ""
                retry()
            }
        }
        .task(id: request) { await loadResults() }
        .task(id: term + (player.canStream ? " online" : " offline") + submitted) {
            suggestions = SearchSuggestions()
            guard typing, player.canStream, !term.isEmpty else { return }
            let text = term
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let found = try? await music.suggestions(text) else { return }
            if !Task.isCancelled, term == text { suggestions = found }
        }
    }

    private func offlineNotice(empty: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(empty ? "No local matches. Try a different title or artist." : "Only music on this phone is available.")
                .font(.subheadline).foregroundStyle(.secondary)
            Button("Browse downloads", systemImage: "arrow.down.circle") { screens.open(.downloads) }
        }
        .padding(.vertical, 20)
    }

    /// YouTube Music's suggestions while typing: searches first, then songs, artists and lists.
    @ViewBuilder
    private func suggestionList(_ hits: LibrarySearchResults) -> some View {
        ForEach(suggestions.queries, id: \.self) { text in
            Button {
                query = text
                run()
            } label: {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(text)
                    Spacer()
                    Image(systemName: "arrow.up.left").foregroundStyle(.secondary).font(.footnote).accessibilityHidden(true)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        let displayed = hits.displayedIDs
        let items = SearchResults.unique(suggestions.items, excluding: displayed)
        if !items.isEmpty {
            Divider().padding(.vertical, 6)
            ForEach(items) { item in
                ItemRow(item: item) {
                    fieldFocused = false
                    screens.openOrPlay(item, music)
                }
            }
        }
    }

    /// Spotify's search field: white, with dark text.
    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(Color.black).accessibilityHidden(true)
            TextField("Search", text: $query,
                      prompt: Text("What do you want to listen to?").foregroundStyle(Color.black.opacity(0.55)))
                .foregroundStyle(Color.black)
                .fontWeight(.medium)
                .focused($fieldFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .onSubmit { run() }
            if !query.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") {
                    query = ""
                    submitted = ""
                    filter = .all
                    fieldFocused = true
                    retry()
                }
                .labelStyle(.iconOnly)
                .foregroundStyle(Color.black.opacity(0.5))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var recent: some View {
        if rememberSearches, !library.library.recentSearches.isEmpty {
            SectionHeader(title: "Recent searches") {
                Button("Clear") { library.clearRecentSearches() }
            }
            ForEach(library.library.recentSearches, id: \.self) { text in
                Button {
                    query = text
                    run()
                } label: {
                    HStack {
                        Image(systemName: "clock").foregroundStyle(.secondary).accessibilityHidden(true)
                        Text(text)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.secondary).font(.footnote).accessibilityHidden(true)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Remove from recent searches", systemImage: "minus.circle", role: .destructive) {
                        library.forgetSearch(text)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var moodGrid: some View {
        ForEach(moods) { group in
            SectionHeader(group.title)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(group.moods) { mood in
                    // Spotify's browse tiles: the mood's own colour, its name in bold white.
                    NavigationLink(value: Route.mood(mood)) {
                        let color = Color(argb: mood.color)
                        Text(mood.title)
                            .font(.headline.weight(.heavy))
                            .foregroundStyle(Color.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(12)
                            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                            .background {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(LinearGradient(colors: [color, color.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .overlay(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.18)))
                            }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(SearchFilter.allCases, id: \.self) { option in
                    Button(option.title) {
                        filter = option
                        run()
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(option == filter ? Color.appAccent : Color.surface, in: Capsule())
                    .foregroundStyle(option == filter ? Color.black : Color.primary)
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(option == filter ? .isSelected : [])
                }
            }
        }
        .padding(.top, 12)
    }

    /// Matches among the phone's own songs and playlists, above YouTube Music's results.
    @ViewBuilder
    private func onThisPhone(_ hits: LibrarySearchResults) -> some View {
        let playlists = hits.playlists
        let songs = hits.songs
        if !hits.isEmpty {
            SectionHeader("In your library")
            ForEach(playlists) { playlist in
                NavigationLink(value: Route.localPlaylist(playlist.id)) {
                    HStack(spacing: 12) {
                        PlaylistCover(items: playlist.items, cover: playlist.cover, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(playlist.name).lineLimit(1)
                            Text("Your playlist · \(MusicService.songs(playlist.items.count))").font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            ForEach(hits.smartPlaylists) { smart in SmartPlaylistRow(smart: smart) }
            ForEach(hits.lists) { item in row(item, in: hits.lists) }
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                ItemRow(item: item, showsDuration: true) {
                    music.play(list: songs, startingAt: index, name: "Your library: \(term)")
                }
            }
        }
    }

    @ViewBuilder
    private func allResults(_ results: SearchResults, hasLocal: Bool) -> some View {
        if results.isEmpty && !hasLocal {
            Text("Nothing found.").foregroundStyle(.secondary).padding(.vertical, 30)
        } else {
            if let top = results.top {
                SectionHeader("Top result")
                TopResult(item: top)
            }
            if !results.songs.isEmpty {
                SectionHeader(title: "Songs") { Button("More") { filter = .songs; run() } }
                ForEach(Array(results.songs.prefix(3))) { item in row(item, in: results.songs) }
            }
            cards("Albums", results.albums)
            cards("Playlists", results.playlists)
            if !results.artists.isEmpty {
                SectionHeader("Artists")
                ForEach(Array(results.artists.prefix(3))) { item in row(item, in: results.artists) }
            }
            if !results.videos.isEmpty {
                SectionHeader("Videos")
                ForEach(Array(results.videos.prefix(3))) { item in row(item, in: results.videos) }
            }
        }
    }

    @ViewBuilder
    private func cards(_ title: String, _ items: [MediaItem]) -> some View {
        if !items.isEmpty {
            SectionHeader(title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items) { item in ItemCard(item: item, size: 120) { screens.openOrPlay(item, music) } }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ item: MediaItem, in list: [MediaItem]) -> some View {
        ItemRow(item: item, showsDuration: true) {
            if item.isTrack, let index = list.firstIndex(of: item), filter == .songs || filter == .videos {
                music.play(list: list, startingAt: index, name: "Search: \(submitted)")
            } else {
                screens.openOrPlay(item, music)
            }
        }
    }

    private func run() {
        guard !term.isEmpty else { return }
        fieldFocused = false
        if term != submitted { filter = .all }
        submitted = term
        library.recordSearch(term)
        retry()
    }

    private func retry() {
        results = nil
        filtered = []
        problem = nil
        loading = !submitted.isEmpty && player.canStream
        request = UUID()
    }

    private func loadResults() async {
        let token = request, text = submitted, chosen = filter
        guard loading, player.canStream, !text.isEmpty else { return }
        do {
            if chosen == .all || chosen == .videos {
                let response = try await music.search(text)
                guard token == request, !Task.isCancelled else { return }
                if chosen == .all { results = response } else { filtered = response.videos }
            } else {
                let response = try await music.search(text, filter: chosen)
                guard token == request, !Task.isCancelled else { return }
                filtered = response
            }
        } catch {
            guard token == request, !Task.isCancelled else { return }
            problem = "Search did not work: \(PlayerController.describe(error))"
        }
        loading = false
    }
}

/// The top search result with Play and Radio.
private struct TopResult: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        HStack(spacing: 14) {
            Artwork(url: item.artwork(size: 300), size: 84, corner: item.kind == .artist ? 42 : 8, circle: item.kind == .artist)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.headline).lineLimit(2)
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                HStack(spacing: 8) {
                    if item.kind == .artist {
                        Button("Open", systemImage: "person") { screens.openOrPlay(item, music) }.buttonStyle(.borderedProminent)
                    } else {
                        Button("Play", systemImage: "play.fill") { music.play(item) }.buttonStyle(.borderedProminent)
                        if let route = AppScreens.route(for: item) {
                            Button("Open") { screens.open(route) }.buttonStyle(.bordered)
                        }
                    }
                    if item.isTrack {
                        Button("Radio", systemImage: "dot.radiowaves.left.and.right") { music.startRadio(item) }.buttonStyle(.bordered)
                    }
                }
                .controlSize(.small)
                .padding(.top, 6)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
        .contextMenu { ItemActions(item: item) }
    }
}

/// A mood or genre page: YouTube Music's own shelves for it.
struct MoodView: View {
    let mood: Mood
    @Environment(MusicService.self) private var music
    @State private var shelves: [Shelf] = []
    @State private var problem: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else if shelves.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
                }
                ForEach(shelves) { ShelfView(shelf: $0) }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(mood.title)
        .task { if shelves.isEmpty { await load() } }
    }

    private func load() async {
        do {
            shelves = try await music.shelves(for: mood)
            problem = nil
        } catch {
            problem = "This page did not load: \(PlayerController.describe(error))"
        }
    }
}

/// An artist's songs, from a songs-only search for their name.
struct ArtistSongsView: View {
    let name: String
    @Environment(MusicService.self) private var music
    @State private var songs: [MediaItem] = []
    @State private var problem: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else if songs.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
                } else {
                    HStack(spacing: 10) {
                        Button("Play", systemImage: "play.fill") { music.play(list: songs, startingAt: 0, name: name) }
                            .buttonStyle(.borderedProminent)
                        Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: songs, name: name) }
                            .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 12)
                }
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                    ItemRow(item: item, showsDuration: true) { music.play(list: songs, startingAt: index, name: name) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(name)
        .task { if songs.isEmpty { await load() } }
    }

    private func load() async {
        do {
            songs = try await music.search(name, filter: .songs).filter(\.isTrack)
            problem = songs.isEmpty ? "No songs found for \(name)." : nil
        } catch {
            problem = "Songs did not load: \(PlayerController.describe(error))"
        }
    }
}

extension Color {
    /// A colour from YouTube Music's 0xAARRGGBB value.
    init(argb: UInt32) {
        self.init(
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255)
    }
}
