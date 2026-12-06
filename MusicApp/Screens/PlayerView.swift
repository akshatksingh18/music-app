import MusicCore
import SwiftUI

/// The full player (mockup A): big artwork, title and like, scrubber, controls, output, queue.
struct PlayerView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss

    @State private var scrubbing: Double?

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            artwork(state)
            Spacer(minLength: 20)
            titleRow(state)
            scrubber(state)
            controls(state)
            bottomRow
            statusLine
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .background(Color.black.ignoresSafeArea())
        .sheet(isPresented: $screens.showQueue) { QueueView() }
    }

    private var header: some View {
        HStack {
            Button("Close", systemImage: "chevron.down") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
            Spacer()
            VStack(spacing: 2) {
                Text("PLAYING FROM").font(.caption2).foregroundStyle(.secondary)
                Text(music.playingFrom ?? "YouTube Music").font(.footnote.bold()).lineLimit(1)
            }
            Spacer()
            Menu {
                if let item = player.state.item { ItemActions(item: item) }
                Button("Show the YouTube Music page", systemImage: "safari") {
                    dismiss()
                    screens.showPage = true
                }
            } label: {
                Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44)
            }
        }
        .padding(.top, 8)
    }

    private func artwork(_ state: PlaybackState) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Artwork(url: state.artworkURL, size: side, corner: 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func titleRow(_ state: PlaybackState) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(state.adShowing ? "Skipping an ad…" : (state.title.isEmpty ? "Nothing playing" : state.title))
                    .font(.title2.bold()).lineLimit(1)
                Text(state.adShowing ? "Muted until it ends" : state.artist)
                    .font(.body).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let item = state.item {
                let liked = library.isLiked(item.videoId)
                Button(liked ? "Remove from liked songs" : "Like", systemImage: liked ? "heart.fill" : "heart") {
                    library.toggleLike(item)
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(liked ? Color.appAccent : .primary)
            }
        }
    }

    private func scrubber(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let length = max(state.duration, 1)
            let shown = scrubbing ?? min(player.position(at: context.date), length)
            VStack(spacing: 2) {
                Slider(
                    value: Binding(get: { shown }, set: { scrubbing = $0 }),
                    in: 0...length,
                    onEditingChanged: { editing in
                        if !editing, let target = scrubbing {
                            player.control(.seek(target))
                            scrubbing = nil
                        }
                    })
                    .disabled(state.duration <= 0 || state.adShowing)
                HStack {
                    Text(formatTime(shown))
                    Spacer()
                    Text("-" + formatTime(max(state.duration - shown, 0)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 14)
    }

    private func controls(_ state: PlaybackState) -> some View {
        HStack {
            Button("Shuffle", systemImage: "shuffle") { player.command("shuffle") }
                .font(.title3)
            Spacer()
            Button("Previous", systemImage: "backward.fill") { player.control(.previous) }
                .font(.title)
            Spacer()
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.circle.fill" : "play.circle.fill") {
                player.control(.toggle)
            }
            .font(.system(size: 68))
            .foregroundStyle(Color.appAccent)
            Spacer()
            Button("Next", systemImage: "forward.fill") { player.control(.next) }
                .font(.title)
            Spacer()
            Button("Repeat", systemImage: state.repeatMode == "one" ? "repeat.1" : "repeat") { player.command("repeat") }
                .font(.title3)
                .foregroundStyle(state.repeatMode == "off" ? Color.primary : Color.appAccent)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.vertical, 10)
    }

    private var bottomRow: some View {
        HStack {
            OutputPicker().frame(width: 44, height: 44)
            Spacer()
            Button("Lyrics", systemImage: "quote.bubble") {}
                .disabled(true)
                .help("Lyrics come in phase 2")
            Spacer()
            Button("Queue", systemImage: "list.bullet") { screens.showQueue = true }
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.plain)
    }

    private var statusLine: some View {
        let today = player.adTally.counts(on: Date())
        let ads = player.settings.adRemoval ? "Ad-free · \(today.removed) removed today" : "Ad removal off"
        let locked = player.settings.keepAlive ? " · Plays when locked" : ""
        return Text(ads + locked)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }
}

/// The mini player above the tab bar; tap it for the full player.
struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    var body: some View {
        let state = player.state
        HStack(spacing: 10) {
            Artwork(url: state.artworkURL, size: 32, corner: 5)
            VStack(alignment: .leading, spacing: 0) {
                Text(state.adShowing ? "Skipping an ad…" : (state.title.isEmpty ? "Not playing" : state.title))
                    .font(.footnote.bold()).lineLimit(1)
                if !state.artist.isEmpty, !state.adShowing {
                    Text(state.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.fill" : "play.fill") {
                player.control(.toggle)
            }
            .font(.title3)
            Button("Next", systemImage: "forward.fill") { player.control(.next) }
                .font(.body)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onTapGesture { screens.showPlayer = true }
    }
}
