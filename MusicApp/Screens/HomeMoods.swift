import MusicCore
import SwiftUI

/// Home's top row (Spotify's): the picture that opens the drawer, All, then YouTube Music's mood
/// chips (Relax, Energize, Workout…). A mood picked shows Home filtered to it; All, or the mood
/// again, brings Home back.
struct MoodChipRow: View {
    let moods: [HomeChip]
    @Binding var picked: HomeChip?

    var body: some View {
        HStack(spacing: 8) {
            MenuButton()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("All", on: picked == nil) { picked = nil }
                    ForEach(moods) { mood in
                        let on = picked == mood
                        chip(mood.title, on: on) { picked = on ? nil : mood }
                    }
                }
            }
            .contentMargins(.trailing, 16, for: .scrollContent)
            .padding(.trailing, -16)
        }
        .padding(.top, 2)
        .padding(.bottom, 6)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        FilterChip(title: title, picked: on) {
            withAnimation(.easeOut(duration: 0.2)) { action() }
        }
    }
}

/// Home filtered to one mood: YouTube Music's own shelves for it.
struct MoodShelves: View {
    let mood: HomeChip
    @Environment(MusicService.self) private var music
    @State private var shelves: [Shelf] = []
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let problem, shelves.isEmpty {
                LoadProblem(message: problem) { Task { await load() } }
            } else if shelves.isEmpty {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
            }
            ForEach(shelves) { ShelfView(shelf: $0) }
        }
        .task(id: mood) { await load() }
    }

    private func load() async {
        shelves = []
        problem = nil
        do {
            let feed = try await loadWithRetry { try await music.home(mood: mood) }
            // Another mood was picked meanwhile.
            guard !Task.isCancelled else { return }
            shelves = feed.shelves
            if shelves.isEmpty { problem = "YouTube Music has nothing for \(mood.title) right now." }
            await music.restOfHome(after: feed) { shelves = HomeFeed.joined(shelves, $0) }
        } catch {
            guard !Task.isCancelled else { return }
            problem = "\(mood.title) did not load: \(PlayerController.describe(error))"
        }
    }
}
