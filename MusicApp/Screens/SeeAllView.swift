import MusicCore
import SwiftUI

/// A shelf in full (See all): its "More" page from YouTube Music when it has one (an artist's
/// albums, a mood's playlists, a Home shelf's list), else every item the shelf brought. Songs
/// show as rows with Play all; albums, playlists and artists as a grid of cards.
struct SeeAllView: View {
    let shelf: Shelf
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @Environment(PlayerController.self) private var player
    @State private var shelves: [Shelf]?
    @State private var problem: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let shelves {
                    if shelves.count == 1, let only = shelves.first {
                        full(only)
                    } else {
                        ForEach(shelves) { ShelfView(shelf: $0) }
                    }
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle(shelf.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { if shelves == nil { await load() } }
    }

    @ViewBuilder
    private func full(_ shown: Shelf) -> some View {
        let songs = shown.items.filter(\.isTrack)
        if songs.count * 2 > shown.items.count {
            PlayShuffleButtons(list: songs, name: shelf.title)
                .padding(.top, 12)
            ForEach(Array(shown.items.enumerated()), id: \.offset) { _, item in
                ItemRow(item: item, isCurrent: item.videoId != nil && item.videoId == player.state.videoId, showsDuration: true) {
                    if item.isTrack, let index = songs.firstIndex(of: item) {
                        music.play(list: songs, startingAt: index, name: shelf.title)
                    } else {
                        screens.openOrPlay(item, music)
                    }
                }
            }
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], alignment: .leading, spacing: 16) {
                ForEach(Array(shown.items.enumerated()), id: \.offset) { _, item in
                    ItemCard(item: item, size: 160) { screens.openOrPlay(item, music) }
                }
            }
            .padding(.top, 12)
        }
    }

    private func load() async {
        // No "More" page (or one opened elsewhere): the shelf's own items, all of them.
        guard let link = shelf.more, !link.isList, !link.isArtist else {
            shelves = [shelf]
            return
        }
        do {
            let loaded = try await music.shelves(for: link)
            shelves = loaded.isEmpty ? [shelf] : loaded
            problem = nil
        } catch {
            problem = "This page did not load: \(PlayerController.describe(error))"
        }
    }
}
