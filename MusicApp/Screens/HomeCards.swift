import MusicCore
import SwiftUI

/// Pick of the day: the song on a wide card in its cover's colour, with a play button.
struct PickCard: View {
    let song: MediaItem
    let note: String
    let action: () -> Void
    @Environment(PlayerController.self) private var player

    var body: some View {
        let unplayable = !player.canStream && !player.downloads.contains(song.videoId)
        Button(action: action) {
            HStack(spacing: 14) {
                Artwork(url: song.artwork(size: 400), size: 84, corner: 6)
                VStack(alignment: .leading, spacing: 4) {
                    Text(song.title).font(.headline.bold()).foregroundStyle(.white).lineLimit(2)
                    HStack(spacing: 4) {
                        DownloadMark(videoId: song.videoId)
                        Text(song.artist.isEmpty ? song.subtitle : song.artist).lineLimit(1)
                    }
                    .font(.subheadline)
                    Text(note).font(.caption).lineLimit(2)
                }
                .foregroundStyle(Color.onTile)
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .foregroundStyle(.black)
                    .frame(width: 40, height: 40)
                    .background(.white, in: Circle())
                    .accessibilityHidden(true)
            }
            .padding(12)
            .background { CoverPaint(url: song.artwork(size: 400), name: song.title) }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .disabled(unplayable)
        // With no stream (offline, offline mode), a song not downloaded cannot play.
        .opacity(unplayable ? 0.4 : 1)
        .accessibilityHint(unplayable ? "Not downloaded; needs a connection" : "Plays the song")
        .contextMenu { ItemActions(item: song) }
    }
}

/// Your week and Your month (Spotify's listening stats): a heading over a flat panel with the
/// minutes in large type.
struct RecapCard: View {
    let title: String
    let minutes: Int
    /// Against the time before, in percent.
    let change: Int?
    let artist: String?
    var song: String?

    private var summary: String {
        [artist.map { "Most played: \($0)" }, change?.changeLabel].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(minutes.formatted()) min").font(.largeTitle.bold())
                        .accessibilityLabel("\(minutes) \(minutes == 1 ? "minute" : "minutes")")
                    if !summary.isEmpty { Text(summary).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                    if let song { Text("Top song: \(song)").font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(.secondary).accessibilityHidden(true)
            }
            .padding(16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 8))
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
    }
}
