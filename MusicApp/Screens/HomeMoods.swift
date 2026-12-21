import MusicCore
import SwiftUI

/// Home's top row (Spotify's): the Settings gear, All, then YouTube Music's mood
/// chips (Relax, Energize, Workout…). A mood picked shows Home filtered to it; All, or the mood
/// again, brings Home back.
struct MoodChipRow: View {
    let moods: [HomeChip]
    @Binding var picked: HomeChip?

    var body: some View {
        HStack(spacing: 8) {
            SettingsButton()
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip("All", on: picked == nil) { picked = nil }
                    ForEach(moods) { mood in
                        let on = picked == mood
                        chip(mood.title, on: on) { picked = on ? nil : mood }
                    }
                }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 16)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(title) {
            withAnimation(.easeOut(duration: 0.2)) { action() }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(on ? Color.appAccent : Color.surface, in: Capsule())
        .foregroundStyle(on ? Color.black : Color.primary)
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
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
            shelves = feed.shelves
            if shelves.isEmpty { problem = "YouTube Music has nothing for \(mood.title) right now." }
        } catch {
            problem = "\(mood.title) did not load: \(PlayerController.describe(error))"
        }
    }
}
