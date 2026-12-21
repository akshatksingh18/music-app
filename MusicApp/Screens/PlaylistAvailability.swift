import MusicCore
import SwiftUI

struct PlaylistAvailability: View {
    let tracks: [MediaItem]
    @Binding var downloadedOnly: Bool
    @Binding var showingMissing: Bool
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(\.editMode) private var editMode
    @State private var submitted = Set<String>()

    var body: some View {
        let check = OfflineCheck(tracks: tracks, library: player.downloads.library, queue: player.downloader.state)
        VStack(alignment: .leading, spacing: 6) {
            if check.total > 0 {
                Button { screens.open(.downloads) } label: {
                    Label("\(check.ready) of \(check.total) ready" + progress(check), systemImage: "arrow.down.circle")
                        .font(.subheadline).foregroundStyle(Color.appAccent)
                        .frame(minHeight: 44)
                }
                .accessibilityHint("Opens downloads")
                VStack(alignment: .leading, spacing: 6) {
                    ViewThatFits(in: .horizontal) {
                        HStack { summary(check) }
                        VStack(alignment: .leading) { summary(check) }
                    }
                    ProgressView(value: Double(check.ready), total: Double(check.total))
                        .tint(Color.appAccent).accessibilityLabel("Available offline")
                    if showingMissing { controls(check) }
                }
                .padding(12)
                .background(Color.surface, in: RoundedRectangle(cornerRadius: 10))
                if !showingMissing {
                    HStack { chip("All songs", false); chip("Downloaded", true) }
                }
            }
        }
        .buttonStyle(.plain)
        .onChange(of: check.queuedIDs) { _, ids in submitted.formIntersection(ids) }
        .onChange(of: check.missing.isEmpty) { _, complete in
            if complete { showingMissing = false }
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

    @ViewBuilder
    private func summary(_ check: OfflineCheck) -> some View {
        let duration = formatTime(check.seconds)
        Text(check.unknownDurations == 0 ? "\(duration) offline" :
             (check.seconds > 0 ? "At least \(duration) offline" : "Duration unavailable"))
            .font(.subheadline.bold())
        if !check.missing.isEmpty {
            Spacer(minLength: 0)
            Button(showingMissing ? "Show all" : "Missing · \(check.missing.count)") {
                showingMissing.toggle()
            }
            .disabled(editMode?.wrappedValue.isEditing == true)
            .font(.subheadline.bold()).foregroundStyle(Color.appAccent)
            .frame(minHeight: 44)
        }
    }

    @ViewBuilder
    private func controls(_ check: OfflineCheck) -> some View {
        if !check.toDownload.isEmpty {
            Button(player.canStream ? "Download missing" : "Queue for later") {
                let fresh = OfflineCheck(tracks: tracks, library: player.downloads.library, queue: player.downloader.state)
                submitted.formUnion(fresh.toDownload.map(\.id))
                player.downloader.enqueue(fresh.toDownload)
            }
            .buttonStyle(.borderedProminent).foregroundStyle(.black)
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

    private func chip(_ title: String, _ on: Bool) -> some View {
        Button { downloadedOnly = on } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(downloadedOnly == on ? Color.appAccent : Color.surface, in: Capsule())
                .foregroundStyle(downloadedOnly == on ? Color.black : Color.primary)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(downloadedOnly == on ? .isSelected : [])
    }
}
