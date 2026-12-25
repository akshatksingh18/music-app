import MusicCore
import SwiftUI

struct PlaylistAvailability: View {
    let tracks: [MediaItem]
    @Binding var showingMissing: Bool
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(\.editMode) private var editMode
    @State private var submitted = Set<String>()

    var body: some View {
        let check = OfflineCheck(tracks: tracks, library: player.downloads.library, queue: player.downloader.state)
        // Nothing kept or on its way: the download button above says it all, with no empty row here.
        if check.ready > 0 || !check.queuedIDs.isEmpty || showingMissing {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Button { screens.open(.downloads) } label: {
                        Label("\(check.ready) of \(check.total) ready" + progress(check), systemImage: "arrow.down.circle.fill")
                            .font(.footnote).foregroundStyle(Color.appAccent).lineLimit(1)
                            .frame(minHeight: 36)
                    }
                    .accessibilityHint("\(offline(check)). Opens downloads")
                    Spacer(minLength: 0)
                    if !check.missing.isEmpty {
                        Button(showingMissing ? "Show all" : "Missing · \(check.missing.count)") { showingMissing.toggle() }
                            .disabled(editMode?.wrappedValue.isEditing == true)
                            .font(.footnote.bold()).foregroundStyle(.secondary)
                            .frame(minHeight: 36)
                    }
                }
                if showingMissing {
                    Text(offline(check)).font(.footnote).foregroundStyle(.secondary)
                    controls(check)
                }
            }
            .buttonStyle(.tap)
            .onChange(of: check.queuedIDs) { _, ids in submitted.formIntersection(ids) }
            .onChange(of: check.missing.isEmpty) { _, complete in
                if complete { showingMissing = false }
            }
        }
        if showingMissing {
            ForEach(check.missing) { song in
                HStack(spacing: 12) {
                    Artwork(url: song.thumbnail, size: 44, corner: 5)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title).lineLimit(2)
                        Text(song.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    DownloadMark(videoId: song.videoId)
                    SongMoreButton(item: song)
                }
            }
        }
    }

    private func progress(_ check: OfflineCheck) -> String {
        guard !check.queuedIDs.isEmpty else { return "" }
        return " · " + (player.downloader.waitingReason ?? "\(check.queuedIDs.count) downloading")
    }

    private func offline(_ check: OfflineCheck) -> String {
        let duration = formatTime(check.seconds)
        return check.unknownDurations == 0 ? "\(duration) offline"
            : (check.seconds > 0 ? "At least \(duration) offline" : "Duration unavailable")
    }

    @ViewBuilder
    private func controls(_ check: OfflineCheck) -> some View {
        if !check.toDownload.isEmpty {
            Button(player.canStream ? "Download missing" : "Queue for later") {
                let fresh = OfflineCheck(tracks: tracks, library: player.downloads.library, queue: player.downloader.state)
                submitted.formUnion(fresh.toDownload.map(\.id))
                player.downloader.enqueue(fresh.toDownload)
            }
            .mainButton()
        }
        let own = check.cancellable(from: submitted)
        if !own.isEmpty {
            Button("Cancel \(MusicService.songs(own.count))", role: .destructive) {
                player.downloader.cancel(own)
                submitted.removeAll()
            }
            .frame(minHeight: 44)
        }
    }
}
