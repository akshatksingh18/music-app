import MusicCore
import SwiftUI

/// Other lyrics: every version LRCLIB has for the song, to pick the right one when the usual
/// lyrics are another recording's or missing.
struct LyricsPicker: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var versions: [LRCLIBRecord]?
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            List {
                if let videoId = item.videoId, LyricsChoices.all[videoId] != nil {
                    Button("Use the usual lyrics", systemImage: "arrow.uturn.backward") { pick(nil) }
                }
                if let versions {
                    if versions.isEmpty {
                        Text("LRCLIB has no lyrics for this title and artist.").foregroundStyle(.secondary)
                    }
                    ForEach(Array(versions.enumerated()), id: \.offset) { _, version in
                        Button { pick(version) } label: { row(version) }
                    }
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            }
            .scrollContentBackground(.hidden)
            .buttonStyle(.tap)
            .navigationTitle("Other lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color.sheet)
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private func row(_ version: LRCLIBRecord) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(version.trackName ?? item.title).lineLimit(1)
            Text(details(version)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            Text(firstWords(version)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    /// "Timed · 3:55 · Album".
    private func details(_ version: LRCLIBRecord) -> String {
        [version.hasSynced ? "Timed" : "Not timed", version.duration.map { formatTime($0) }, version.albumName]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func firstWords(_ version: LRCLIBRecord) -> String {
        let timed = version.syncedLyrics.flatMap { SyncedLyrics(lrc: $0) }?.lines.map(\.text)
        let lines = timed ?? (version.plainLyrics ?? "").components(separatedBy: .newlines)
        return lines.lazy.filter { !$0.isEmpty }.prefix(2).joined(separator: " / ")
    }

    private func pick(_ version: LRCLIBRecord?) {
        if let videoId = item.videoId { music.pickLyrics(version, for: videoId) }
        dismiss()
    }

    private func load() async {
        problem = nil
        do { versions = try await LRCLIBClient.versions(for: item) } catch {
            guard !Task.isCancelled else { return }
            problem = "Other lyrics did not load: \(PlayerController.describe(error))"
        }
    }
}
