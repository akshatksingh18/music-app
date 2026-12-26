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
    /// A pasted link opens what it names instead of being searched for.
    private var link: MusicLink? { MusicLink(term) }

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
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                // The title scrolls away and makes room while searching; the field stays at the top.
                if !searching { TabHeader(title: "Search") { EmptyView() } }
                Section { underField } header: {
                    field
                        .padding(.top, searching ? 8 : 0)
                        .padding(.bottom, 8)
                        .background { Color.appPage.padding(.horizontal, -16) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        // Behind the clock, so nothing shows above the field.
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear.frame(height: 0).background { Color.appPage.ignoresSafeArea(edges: .top) }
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
        // Spotify's top: the picture and the title, no title bar.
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
            guard typing, player.canStream, !term.isEmpty, link == nil else { return }
            let text = term
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let found = try? await music.suggestions(text) else { return }
            if !Task.isCancelled, term == text { suggestions = found }
        }
    }

    /// Under the field: the browse tiles or recent searches, then suggestions and results.
    @ViewBuilder
    private var underField: some View {
        if term.isEmpty {
            if searching, hasRecents {
                RecentSearches {
                    query = $0
                    run()
                }
            } else if player.canStream { BrowseTiles(moods: moods) } else { offlineNotice(empty: false) }
        } else if let link, player.canStream {
            SearchLinkRow(link: link) { fieldFocused = false }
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
                let others = results.excluding(hits.displayedIDs)
                if others.isEmpty, hits.isEmpty, shortcut == nil {
                    Text("Nothing found.").foregroundStyle(.secondary).padding(.vertical, 30)
                } else {
                    if !hits.isEmpty, !others.isEmpty { SectionHeader("From YouTube Music") }
                    SearchResultList(results: others, query: submitted) { library.recordFound($0) }
                }
            } else {
                let displayed = hits.displayedIDs
                let remaining = SearchResults.unique(filtered, excluding: displayed)
                if remaining.isEmpty && hits.isEmpty { Text("No matches.").padding(.vertical, 30) }
                ForEach(remaining) { item in row(item, in: remaining) }
            }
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
            .frame(minHeight: searching ? 40 : 48)
            .background(searching ? Color.surfaceRaised : Color.white, in: RoundedRectangle(cornerRadius: searching ? 20 : 6))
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

    private var chips: some View {
        SideShelf(spacing: 8, showing: filter) {
            ForEach([SearchFilter.artists, .songs, .playlists, .albums, .videos], id: \.self) { option in
                FilterChip(title: option.title, picked: option == filter, clears: true) {
                    filter = option == filter ? .all : option
                    run()
                }
                .id(option)
            }
        }
        .padding(.vertical, 8)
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
                    .padding(.vertical, 8)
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
        guard link == nil else { return }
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
