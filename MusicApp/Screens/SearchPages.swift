import MusicCore
import SwiftUI

/// Recent searches (Spotify's): what was opened from Search with its cover, then what was typed;
/// the cross takes one off.
struct RecentSearches: View {
    /// Searches the words again.
    let search: (String) -> Void
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        SectionHeader(title: "Recent searches") {
            Button("Clear") { library.clearRecentSearches() }
        }
        ForEach(library.library.recentFound) { item in
            HStack(spacing: 0) {
                ItemRow(item: item, showsMore: false) {
                    library.recordFound(item)
                    screens.openOrPlay(item, music)
                }
                cross(item.title) { library.forgetFound(item) }
            }
        }
        ForEach(library.library.recentSearches, id: \.self) { text in
            HStack(spacing: 0) {
                Button { search(text) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            .frame(width: 48, height: 48)
                            .background(Color.surface, in: RoundedRectangle(cornerRadius: 4))
                            .accessibilityHidden(true)
                        Text(text).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.tap)
                .holdOptions(OptionHead(text, detail: "Recent search")) {
                    Button("Remove from recent searches", systemImage: "minus.circle", role: .destructive) {
                        library.forgetSearch(text)
                    }
                }
                cross(text) { library.forgetSearch(text) }
            }
        }
    }

    private func cross(_ name: String, action: @escaping () -> Void) -> some View {
        Button("Remove \(name)", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(width: 36, height: 44)
            .buttonStyle(.tap)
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
        .topFade(mood.browseColor)
        .navigationTitle(mood.title)
        .task { if shelves.isEmpty { await load() } }
    }

    private func load() async {
        do {
            shelves = try await music.shelves(for: mood)
            problem = shelves.isEmpty ? "YouTube Music has nothing here right now." : nil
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
                            .mainButton()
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
