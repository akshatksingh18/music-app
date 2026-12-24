import MusicCore
import SwiftUI

/// A playlist's Add: songs from the phone at once, or any song by searching; each plus adds one
/// and the sheet stays open for the next.
struct AddSongsView: View {
    let playlistId: UUID
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var found: [MediaItem] = []
    @State private var searching = false
    @State private var added = 0

    private var term: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let inside = Set(library.playlist(playlistId)?.items.compactMap(\.videoId) ?? [])
        NavigationStack {
            List {
                PageRows {
                    FindField(prompt: "Search for songs", text: $text).padding(.vertical, 8)
                    ForEach(shown) { item in
                        HStack(spacing: 0) {
                            ItemRow(item: item, holdOpensMenu: false, showsMore: false) { add(item, inside) }
                            let has = inside.contains(item.videoId ?? "")
                            Button(has ? "\(item.title) is in the playlist" : "Add \(item.title)",
                                   systemImage: has ? "checkmark.circle.fill" : "plus.circle") { add(item, inside) }
                                .labelStyle(.iconOnly)
                                .font(.title2)
                                .foregroundStyle(has ? Color.appAccent : Color.secondary)
                                .buttonStyle(.tap)
                                .frame(width: 44, height: 44)
                        }
                    }
                    if searching {
                        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 20)
                    } else if shown.isEmpty {
                        Text(term.isEmpty ? "Search for a song to add." : "No songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                }
            }
            .listStyle(.plain)
            .appPage()
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Add songs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
        .sensoryFeedback(.success, trigger: added)
        .task(id: term) {
            found = []
            guard !term.isEmpty, player.canStream else { return }
            searching = true
            defer { searching = false }
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            let songs = (try? await music.search(term, filter: .songs)) ?? []
            if !Task.isCancelled { found = songs.filter(\.isTrack) }
        }
    }

    /// Before typing: songs played or liked lately. Then the phone's matches, and YouTube Music's.
    private var shown: [MediaItem] {
        let phone = Mixes.recentlyPlayed(history: library.library.history, limit: 30) + library.library.liked.prefix(60)
        var seen = Set<String>()
        let near = term.isEmpty ? phone : (library.library.liked + phone).matching(term)
        return (near.prefix(term.isEmpty ? 60 : 8) + found).filter { seen.insert($0.videoId ?? $0.id).inserted }
    }

    private func add(_ item: MediaItem, _ inside: Set<String>) {
        guard !inside.contains(item.videoId ?? "") else { return }
        library.add(item, toPlaylist: playlistId)
        added += 1
    }
}
