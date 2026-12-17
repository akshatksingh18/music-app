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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                TabHeader(title: "Search") { EmptyView() }
                field
                if fieldFocused, !query.isEmpty, query != submitted {
                    suggestionList
                } else if submitted.isEmpty {
                    recent
                    moodGrid
                } else {
                    chips
                    if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                    } else if let problem {
                        LoadProblem(message: problem) { run() }
                    } else if filter == .all {
                        allResults
                    } else {
                        ForEach(filtered) { item in row(item, in: filtered) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .resetsOnRetap(.search) {
            query = ""
            submitted = ""
            fieldFocused = false
        }
        .scrollDismissesKeyboard(.immediately)
        // Spotify's top: the profile button (Settings) and the title, no title bar.
        .navigationTitle("Search")
        .toolbar(.hidden, for: .navigationBar)
        .task { if moods.isEmpty { moods = (try? await loadWithRetry { try await music.moods() }) ?? [] } }
        .task(id: query) {
            let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                suggestions = SearchSuggestions()
                return
            }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let found = try? await music.suggestions(text) else { return }
            if query.trimmingCharacters(in: .whitespacesAndNewlines) == text { suggestions = found }
        }
    }

    /// YouTube Music's suggestions while typing: searches first, then songs, artists and lists.
    @ViewBuilder
    private var suggestionList: some View {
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
        if !suggestions.items.isEmpty {
            Divider().padding(.vertical, 6)
            ForEach(suggestions.items) { item in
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
    private var onThisPhone: some View {
        let playlists = library.library.playlists(matching: submitted)
        let songs = library.library.songs(matching: submitted, limit: 4)
        if !playlists.isEmpty || !songs.isEmpty {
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
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                ItemRow(item: item, showsDuration: true) {
                    music.play(list: songs, startingAt: index, name: "Your library: \(submitted)")
                }
            }
        }
    }

    @ViewBuilder
    private var allResults: some View {
        onThisPhone
        if let results, results.isEmpty {
            Text("Nothing found.").foregroundStyle(.secondary).padding(.vertical, 30)
        } else if let results {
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
            if item.isTrack, let index = list.firstIndex(of: item), filter == .songs {
                music.play(list: list, startingAt: index, name: "Search: \(submitted)")
            } else {
                screens.openOrPlay(item, music)
            }
        }
    }

    private func run() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        fieldFocused = false
        submitted = text
        library.recordSearch(text)
        loading = true
        problem = nil
        let chosen = filter
        Task {
            do {
                if chosen == .all {
                    results = try await music.search(text)
                } else {
                    filtered = try await music.search(text, filter: chosen)
                }
            } catch {
                problem = "Search did not work: \(PlayerController.describe(error))"
            }
            loading = false
        }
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
