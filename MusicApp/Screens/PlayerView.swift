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
    @State private var showLyrics = false

    /// The song playing, with its artist and album links once they loaded.
    private var nowPlaying: MediaItem? {
        guard let item = player.state.item else { return nil }
        if let current = music.current, current.videoId == item.videoId {
            var merged = current
            merged.thumbnail = item.thumbnail ?? current.thumbnail
            return merged
        }
        return item
    }

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            if showLyrics {
                LyricsPanel(item: nowPlaying)
            } else {
                artwork(state)
            }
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
                if let item = nowPlaying { ItemActions(item: item) }
                sleepMenu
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
            if let item = nowPlaying {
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
        let state = player.state
        return HStack {
            OutputPicker().frame(width: 44, height: 44)
            Spacer()
            Button("Lyrics", systemImage: showLyrics ? "quote.bubble.fill" : "quote.bubble") { showLyrics.toggle() }
                .foregroundStyle(showLyrics ? Color.appAccent : Color.primary)
                .disabled(state.videoId == nil)
            Spacer()
            Menu { sleepOptions } label: {
                Image(systemName: music.sleepTimer == nil ? "moon.zzz" : "moon.zzz.fill")
                    .foregroundStyle(music.sleepTimer == nil ? Color.primary : Color.appAccent)
            }
            Spacer()
            Button("Queue", systemImage: "list.bullet") { screens.showQueue = true }
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.plain)
    }

    private var sleepMenu: some View {
        Menu("Sleep timer", systemImage: "moon.zzz") { sleepOptions }
    }

    @ViewBuilder
    private var sleepOptions: some View {
        Section("Pause music after") {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutes") { music.setSleepTimer(.at(Date().addingTimeInterval(Double(minutes) * 60))) }
            }
            Button("End of this song") { music.setSleepTimer(.endOfSong) }
            if music.sleepTimer != nil {
                Button("Turn off", role: .destructive) { music.setSleepTimer(nil) }
            }
        }
    }

    private var statusLine: some View {
        let today = player.adTally.counts(on: Date())
        let ads = player.settings.adRemoval ? "Ad-free · \(today.removed) removed today" : "Ad removal off"
        let locked = player.settings.keepAlive ? " · Plays when locked" : ""
        var sleep = ""
        switch music.sleepTimer {
        case .at(let date): sleep = " · Sleep at " + date.formatted(date: .omitted, time: .shortened)
        case .endOfSong: sleep = " · Sleep after this song"
        case nil: break
        }
        return Text(ads + locked + sleep)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }
}

/// The mini player above the tab bar; tap it for the full player.
struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    /// The last song played, offered when nothing is playing yet.
    private var resume: MediaItem? {
        player.state.title.isEmpty ? library.library.history.first?.item : nil
    }

    var body: some View {
        let state = player.state
        HStack(spacing: 10) {
            Artwork(url: resume?.thumbnail ?? state.artworkURL, size: 32, corner: 5)
            VStack(alignment: .leading, spacing: 0) {
                Text(state.adShowing ? "Skipping an ad…" : (resume.map { "Resume: \($0.title)" } ?? (state.title.isEmpty ? "Not playing" : state.title)))
                    .font(.footnote.bold()).lineLimit(1)
                if let resume, !resume.artist.isEmpty {
                    Text(resume.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                } else if !state.artist.isEmpty, !state.adShowing {
                    Text(state.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.fill" : "play.fill") {
                if let resume {
                    music.play(resume, from: "Recently played")
                } else {
                    player.control(.toggle)
                }
            }
            .font(.title3)
            Button("Next", systemImage: "forward.fill") { player.control(.next) }
                .font(.body)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) { progress(state) }
        .contentShape(Rectangle())
        .onTapGesture { screens.showPlayer = true }
    }

    /// A thin line showing how far into the song it is.
    private func progress(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geometry in
                let fraction = state.duration > 0 ? min(player.position(at: context.date) / state.duration, 1) : 0
                Rectangle().fill(Color.appAccent).frame(width: geometry.size.width * fraction, height: 2)
            }
            .frame(height: 2)
        }
        .padding(.horizontal, 16)
        .opacity(state.duration > 0 && !state.adShowing ? 1 : 0)
    }
}

/// The song's lyrics in place of the artwork: timed lines that follow the song (tap one to jump
/// there), or plain text.
private struct LyricsPanel: View {
    let item: MediaItem?
    @Environment(MusicService.self) private var music
    @State private var lyrics: MusicService.SongLyrics?
    @State private var message: String?

    var body: some View {
        Group {
            if let lyrics, let synced = lyrics.synced {
                SyncedLyricsView(lyrics: synced, source: lyrics.source)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        if let lyrics {
                            if lyrics.instrumental {
                                Text("Instrumental").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                            } else {
                                Text(lyrics.plain ?? "")
                                    .font(.title3.weight(.semibold))
                                    .lineSpacing(6)
                                    .textSelection(.enabled)
                            }
                            Text(lyrics.source).font(.caption).foregroundStyle(.secondary)
                        } else if let message {
                            Text(message).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 60)
                        } else {
                            ProgressView().frame(maxWidth: .infinity).padding(.top, 60)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 10))
        .task(id: item?.videoId) { await load() }
    }

    private func load() async {
        lyrics = nil
        message = nil
        guard let item else {
            message = "Nothing playing."
            return
        }
        do {
            lyrics = try await music.songLyrics(for: item)
            if lyrics == nil { message = "No lyrics found for this song." }
        } catch {
            message = "Lyrics did not load: \(PlayerController.describe(error))"
        }
    }
}

/// Timed lyrics: the line being sung is bright and kept in the middle; tap a line to jump to it.
private struct SyncedLyricsView: View {
    let lyrics: SyncedLyrics
    let source: String
    @Environment(PlayerController.self) private var player

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 0.25)) { context in
                    // A little ahead, so a line lights up as it starts rather than after.
                    let current = lyrics.lineIndex(at: player.position(at: context.date) + 0.3)
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(lyrics.lines) { line in
                            Text(line.text.isEmpty ? "♪" : line.text)
                                .font(.title2.weight(.bold))
                                .foregroundStyle(.primary)
                                .opacity(line.index == current ? 1 : 0.4)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                                .id(line.index)
                                .onTapGesture { player.control(.seek(line.time)) }
                        }
                        Text(source).font(.caption).foregroundStyle(.secondary).padding(.top, 8)
                    }
                    .padding(16)
                    .animation(.easeOut(duration: 0.2), value: current)
                    .onChange(of: current) { _, line in
                        guard let line else { return }
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(line, anchor: .center) }
                    }
                }
            }
            .onAppear {
                if let line = lyrics.lineIndex(at: player.position(at: Date())) { proxy.scrollTo(line, anchor: .center) }
            }
        }
    }
}
