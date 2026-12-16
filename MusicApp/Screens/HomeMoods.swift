import MusicCore
import SwiftUI

/// YouTube Music's mood chips over Home (Relax, Energize, Workout…): one picked shows Home
/// filtered to it; picked again, Home comes back.
struct MoodChipRow: View {
    let moods: [HomeChip]
    @Binding var picked: HomeChip?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(moods) { mood in
                    let on = picked == mood
                    Button(mood.title) {
                        withAnimation(.easeOut(duration: 0.2)) { picked = on ? nil : mood }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(on ? Color.appAccent : Color.white.opacity(0.1), in: Capsule())
                    .foregroundStyle(on ? Color.black : Color.primary)
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollClipDisabled()
        .padding(.bottom, 14)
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
