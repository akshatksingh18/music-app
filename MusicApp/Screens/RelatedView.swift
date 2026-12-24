import MusicCore
import SwiftUI

/// The player's Related sheet (Qobuz's Explore, YouTube Music's Related tab): shelves of songs
/// like the one playing, its artist's other songs, playlists and similar artists. Opening one
/// closes the player, as any page does; it follows the song as it changes.
struct RelatedView: View {
    let item: MediaItem?
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var shelves: [Shelf] = []
    @State private var loading = true
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let problem {
                        ContentUnavailableView("Related did not load", systemImage: "wifi.exclamationmark",
                                               description: Text(problem))
                    } else if loading {
                        ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                    } else if shelves.isEmpty {
                        ContentUnavailableView("Nothing related", systemImage: "square.stack",
                                               description: Text("YouTube Music has no Related page for this song."))
                    } else {
                        ForEach(shelves) { ShelfView(shelf: $0) }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
            }
            .overlay(alignment: .bottom) { UndoToast().padding(.bottom, 16) }
            .navigationTitle(item.map { "Related to \($0.title)" } ?? "Related")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.fontWeight(.bold) }
            .task(id: item?.videoId) { await load() }
        }
    }

    private func load() async {
        guard let videoId = item?.videoId else {
            shelves = []
            problem = nil
            loading = false
            return
        }
        loading = true
        problem = nil
        do {
            let found = try await music.related(for: videoId)
            // Another song came on meanwhile: these are not its shelves.
            guard !Task.isCancelled else { return }
            shelves = found
        } catch {
            guard !Task.isCancelled else { return }
            problem = PlayerController.describe(error)
        }
        loading = false
    }
}
