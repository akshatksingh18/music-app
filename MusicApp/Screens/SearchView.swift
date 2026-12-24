import MusicCore
import SwiftUI

/// Search (Spotify's): browse tiles; a tap on the field brings the keyboard and recent searches;
/// then suggestions and grouped results with filter chips.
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
    /// From a tap on the field until Cancel: recent searches instead of the browse tiles.
    @State private var searching = false
    @Environment(PlayerController.self) private var player
    @State private var request = UUID()

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var typing: Bool { term != submitted }

    private var local: LibrarySearchResults {
        let files = player.downloads.songs
        // Online, YouTube Music corrects typing mistakes itself; offline the phone does.
        let offline = !player.canStream
        let words = SearchWords(term)
        let matching = files.filter { words.match([$0.title, $0.artist, $0.album], close: offline) }.map { player.downloads.item(of: $0) }
        return library.library.search(term, downloads: matching, songLimit: !offline && (typing || filter == .all) ? 4 : .max,
                                      allowingTypos: offline)
            .matching(typing ? .all : filter, offline: !player.canStream, downloaded: Set(files.map(\.videoId)))
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if term.isEmpty {
                    if searching, hasRecents {
                        RecentSearches {
                            query = $0
                            run()
                        }
                    } else if player.canStream { moodGrid } else { offlineNotice(empty: false) }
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
        // The field stays at the top as the page scrolls; the title makes room while searching.
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                if !searching { TabHeader(title: "Search") { EmptyView() } }
                field
            }
            .padding(.horizontal, 16)
            .padding(.top, searching ? 8 : 0)
            .padding(.bottom, 8)
            .background { Color.appPage.ignoresSafeArea(edges: .top) }
        }
        .onChange(of: fieldFocused) { _, focused in
            if focused { withAnimation(.easeOut(duration: 0.2)) { searching = true } }
        }
        .resetsOnRetap(.search) {
            clear()
            fieldFocused = true
        }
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
                    completed(text)
                    Spacer()
                    Image(systemName: "arrow.up.left").foregroundStyle(.secondary).font(.footnote).accessibilityHidden(true)
                }
                .padding(.vertical, 9)
                .contentShape(Rectangle())
            }
            .buttonStyle(.tap)
        }
        let displayed = hits.displayedIDs
        let items = SearchResults.unique(suggestions.items, excluding: displayed)
        if !items.isEmpty {
            ForEach(items) { item in
                ItemRow(item: item) {
                    fieldFocused = false
                    library.recordFound(item)
                    screens.openOrPlay(item, music)
                }
            }
        }
    }

    /// A suggestion with the typed part grey, so what it adds stands out (Spotify's).
    private func completed(_ text: String) -> Text {
        guard let typed = text.range(of: term, options: [.caseInsensitive, .anchored]) else { return Text(text) }
        return Text("\(Text(text[typed]).foregroundStyle(.secondary))\(Text(text[typed.upperBound...]))")
    }

    private var hasRecents: Bool {
        rememberSearches && !(library.library.recentSearches.isEmpty && library.library.recentFound.isEmpty)
    }

    /// Spotify's search field: white over the browse tiles, dark with Cancel beside it while
    /// searching.
    private var field: some View {
        let ink = searching ? Color.white : Color.black
        return HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(ink).accessibilityHidden(true)
                TextField("Search", text: $query,
                          prompt: Text("What do you want to listen to?").foregroundStyle(ink.opacity(0.6)))
                    .foregroundStyle(ink)
                    .fontWeight(.medium)
                    .focused($fieldFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .onSubmit { run() }
                if !query.isEmpty {
                    Button("Clear", systemImage: "xmark.circle.fill") {
                        clear()
                        fieldFocused = true
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.tap)
                    .foregroundStyle(ink.opacity(0.6))
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(searching ? Color.surfaceRaised : Color.white, in: RoundedRectangle(cornerRadius: searching ? 24 : 6))
            // The whole field takes the tap, not only its line of text.
            .contentShape(Rectangle())
            .onTapGesture { fieldFocused = true }
            if searching {
                Button("Cancel") {
                    clear()
                    fieldFocused = false
                    withAnimation(.easeOut(duration: 0.2)) { searching = false }
                }
                .buttonStyle(.tap)
            }
        }
    }

    private func clear() {
        query = ""
        submitted = ""
        filter = .all
        retry()
    }

    @ViewBuilder
    private var moodGrid: some View {
        ForEach(moods) { group in
            SectionHeader(group.title)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], spacing: 16) {
                ForEach(group.moods) { mood in
                    // Spotify's browse tiles: the mood's own hue, its name in bold white.
                    NavigationLink(value: Route.mood(mood)) {
                        Text(mood.title)
                            .font(.headline)
                            .foregroundStyle(Color.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(12)
                            .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                            .background { TilePaint(hue: TileColor.hue(argb: mood.color) ?? TileColor.hue(for: mood.title)) }
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.tap)
                }
            }
        }
    }

    private var chips: some View {
        SideShelf(spacing: 8, showing: filter) {
            ForEach(SearchFilter.allCases, id: \.self) { option in
                FilterChip(title: option.title, picked: option == filter) {
                    filter = option
                    run()
                }
                .id(option)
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
                .buttonStyle(.tap)
            }
            ForEach(hits.smartPlaylists) { smart in SmartPlaylistRow(smart: smart) }
            ForEach(hits.lists) { item in row(item, in: hits.lists) }
            ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                ItemRow(item: item, showsDuration: true) {
                    library.recordFound(item)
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
                TopResult(item: top) { library.recordFound(top) }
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
            SideShelf {
                ForEach(items) { item in ItemCard(item: item) { library.recordFound(item); screens.openOrPlay(item, music) } }
            }
        }
    }

    @ViewBuilder
    private func row(_ item: MediaItem, in list: [MediaItem]) -> some View {
        ItemRow(item: item, showsDuration: true) {
            library.recordFound(item)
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
