import MusicCore
import SwiftUI

/// The Download button beside a list's Play and Shuffle: downloads every song, cancels while
/// they are downloading, and once all are on the phone offers to remove them. With a phone
/// list's ID, songs added to the list later download too.
struct DownloadButton: View {
    let tracks: [MediaItem]
    var listId: String?
    var collection: OfflineGroup? = nil
    @Environment(MusicService.self) private var music
    @State private var confirmRemove = false

    var body: some View {
        let loaded = music.downloadStatus(of: tracks)
        let status: MusicService.DownloadStatus = collection?.completeList == false && loaded == .done ? .some : loaded
        Button {
            switch status {
            case .none, .some:
                if let collection, !collection.completeList {
                    // The first page can appear before the final tracks arrive.
                    music.download(MediaItem(kind: collection.kind, title: collection.title, browseId: collection.id))
                } else {
                    if let collection { music.player.downloads.remember(collection) }
                    music.download(tracks, listId: listId)
                }
            case .queued: music.cancelDownloads(tracks, listId: listId)
            case .done: confirmRemove = true
            }
        } label: {
            Label(label(status), systemImage: icon(status))
                .labelStyle(.iconOnly)
        }
        .buttonStyle(.tap)
        .font(.title2)
        .foregroundStyle(status == .done || status == .queued ? Color.appAccent : Color.secondary)
        .disabled(tracks.isEmpty)
        .accessibilityLabel(label(status))
        .sensoryFeedback(.selection, trigger: status == .queued)
        .confirmationDialog("Remove these \(tracks.count) downloads from this phone?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove downloads", role: .destructive) { music.removeDownloads(tracks, listId: listId) }
        }
    }

    private func label(_ status: MusicService.DownloadStatus) -> String {
        switch status {
        case .none: "Download"
        case .some: "Download the rest"
        case .queued: "Cancel download"
        case .done: "Downloaded"
        }
    }

    private func icon(_ status: MusicService.DownloadStatus) -> String {
        switch status {
        case .none, .some: "arrow.down.circle"
        case .queued: "stop.circle"
        case .done: "arrow.down.circle.fill"
        }
    }
}

/// A small mark after a song's name: on the phone, or waiting to download.
struct DownloadMark: View {
    let videoId: String?
    @Environment(PlayerController.self) private var player

    var body: some View {
        if let videoId {
            if player.downloads.contains(videoId) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.caption2).foregroundStyle(Color.appAccent)
                    .accessibilityLabel("Downloaded")
            } else if let progress = player.downloader.progress(of: videoId) {
                ProgressView(value: progress)
                    .progressViewStyle(.circular).controlSize(.mini).tint(Color.appAccent)
                    .accessibilityLabel("Downloading")
            } else if player.downloader.isQueued(videoId) {
                Image(systemName: "arrow.down.circle.dotted")
                    .font(.caption2).foregroundStyle(.secondary)
                    .accessibilityLabel("Waiting to download")
            }
        }
    }
}

/// Downloads → Downloading: the song downloading, how many wait, why the queue is not moving,
/// and the songs that failed.
struct DownloadingSection: View {
    @Environment(PlayerController.self) private var player
    @State private var details = false

    var body: some View {
        let downloader = player.downloader
        if downloader.isActive || !downloader.failed.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Downloading") {
                    if downloader.isActive {
                        HStack(spacing: 20) {
                            Button(downloader.paused ? "Resume" : "Pause") { downloader.paused.toggle() }
                                .accessibilityLabel(downloader.paused ? "Resume downloads" : "Pause downloads")
                            Button("Cancel all", role: .destructive) { downloader.cancelAll() }
                        }
                        .font(.subheadline)
                    }
                }
                if downloader.isActive {
                    Button {
                        withAnimation { details.toggle() }
                    } label: {
                        Label(details ? "Hide details" : "\(MusicService.songs(downloader.state.saved.count)) remaining · Details",
                              systemImage: details ? "chevron.up" : "chevron.down")
                    }
                    .font(.subheadline)
                }
                if let item = downloader.shown {
                    HStack(spacing: 12) {
                        Artwork(url: item.thumbnail, size: 40, corner: 5)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).lineLimit(1)
                            ProgressView(value: downloader.progress(of: item.videoId) ?? 0).tint(Color.appAccent)
                        }
                        if downloader.isFetchingWholeFile(item.videoId) {
                            Image(systemName: "bolt.fill").font(.footnote).foregroundStyle(Color.appAccent)
                                .accessibilityLabel("Fetching the whole file")
                        } else if let speed = downloader.speed {
                            Text("\(Int(speed))×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Button("Cancel downloading \(item.title)", systemImage: "xmark") { downloader.cancel(item.videoId ?? "") }
                            .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.tap)
                    }
                }
                if details {
                    ForEach(downloader.state.saved.filter { $0.videoId != downloader.shown?.videoId }) { track in
                        HStack {
                            DownloadMark(videoId: track.videoId)
                            Text(track.title).font(.subheadline).lineLimit(1)
                            Spacer()
                            Button("Cancel \(track.title)", systemImage: "xmark") { downloader.cancel(track.videoId ?? "") }
                                .labelStyle(.iconOnly).frame(width: 44, height: 44).foregroundStyle(.secondary).buttonStyle(.tap)
                        }
                    }
                }
                if !downloader.queue.isEmpty {
                    Text("\(downloader.queue.count) more waiting").font(.footnote).foregroundStyle(.secondary)
                }
                if let reason = downloader.waitingReason {
                    Text(reason).font(.footnote).foregroundStyle(Color.appAccent)
                } else if downloader.isActive {
                    Text("Downloads run while the app is open; the screen stays on here.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if !downloader.failed.isEmpty {
                    HStack {
                        Text("\(downloader.failed.count) did not download").font(.footnote).foregroundStyle(.secondary)
                        Spacer()
                        Button("Try again") { downloader.retryFailed() }.font(.subheadline)
                    }
                }
            }
            .padding(.bottom, 16)
            // Downloading stops in the background, so the phone stays awake while this shows it.
            .onAppear { UIApplication.shared.isIdleTimerDisabled = downloader.isActive && !downloader.paused }
            .onChange(of: downloader.isActive && !downloader.paused) { _, active in UIApplication.shared.isIdleTimerDisabled = active }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        }
    }
}
