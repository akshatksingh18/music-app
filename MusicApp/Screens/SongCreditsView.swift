import MusicCore
import SwiftUI

/// Song credits (Spotify's): who performed, wrote and produced a song, as YouTube Music lists them.
struct SongCreditsView: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var credits: [SongCredit]?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 12) {
                        Artwork(url: item.thumbnail, size: 48, corner: 4)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).font(.headline).lineLimit(2)
                            Text(item.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    if let credits {
                        if credits.isEmpty {
                            Text("YouTube Music has no credits for this song.").foregroundStyle(.secondary)
                        }
                        ForEach(credits) { credit in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(credit.role).font(.headline)
                                ForEach(Array(credit.names.enumerated()), id: \.offset) { _, name in
                                    Text(name).foregroundStyle(.secondary)
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    } else if let problem {
                        LoadProblem(message: problem) { Task { await load() } }
                    } else {
                        ProgressView().frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .navigationTitle("Song credits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.sheet)
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private func load() async {
        guard let videoId = item.videoId else { return credits = [] }
        problem = nil
        do { credits = try await music.credits(of: videoId) } catch {
            guard !Task.isCancelled else { return }
            problem = "The credits did not load: \(PlayerController.describe(error))"
        }
    }
}

extension MusicService {
    /// YouTube Music's own credits page for a song; empty when it has none.
    func credits(of videoId: String) async throws -> [SongCredit] {
        try await fetch("browse", ["browseId": CatalogParser.creditsBrowseId(of: videoId)]) { CatalogParser.credits(in: $0) }
    }
}
