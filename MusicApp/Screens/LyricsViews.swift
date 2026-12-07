import MusicCore
import SwiftUI

/// The song's lyrics in place of the artwork: timed lines that follow the song, or plain text.
/// The expand button opens them full screen.
struct LyricsPanel: View {
    let item: MediaItem?
    @Environment(MusicService.self) private var music
    @State private var lyrics: MusicService.SongLyrics?
    @State private var message: String?
    @State private var fullScreen = false

    var body: some View {
        LyricsBody(lyrics: lyrics, message: message, large: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .topTrailing) {
                if lyrics != nil {
                    Button("Full screen", systemImage: "arrow.up.left.and.arrow.down.right") { fullScreen = true }
                        .labelStyle(.iconOnly)
                        .font(.footnote.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .background(Color.surfaceRaised, in: Circle())
                        .padding(8)
                        .buttonStyle(.plain)
                }
            }
            .fullScreenCover(isPresented: $fullScreen) { FullLyricsView(item: item, lyrics: lyrics) }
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

/// Timed lyrics when there are any, else plain text, else a message or a spinner.
private struct LyricsBody: View {
    let lyrics: MusicService.SongLyrics?
    let message: String?
    let large: Bool

    var body: some View {
        if let lyrics, let synced = lyrics.synced {
            SyncedLyricsView(lyrics: synced, source: lyrics.source, large: large)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let lyrics {
                        if lyrics.instrumental {
                            Text("Instrumental").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        } else {
                            Text("These lyrics are not timed to the song.").font(.caption).foregroundStyle(.secondary)
                            Text(lyrics.plain ?? "")
                                .font(large ? .title2.weight(.bold) : .title3.weight(.semibold))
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
                .padding(large ? 24 : 16)
            }
        }
    }
}

/// Timed lyrics, the way Spotify shows them: the line being sung fills in word by word and sits
/// in the upper part of the view; lines already sung fade away above it; tap a line to jump there.
struct SyncedLyricsView: View {
    let lyrics: SyncedLyrics
    let source: String
    var large = false
    @Environment(PlayerController.self) private var player

    /// Lines light up this far ahead of their stamp, so they start as the singing does.
    private let lead: TimeInterval = 0.15

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    let position = player.position(at: context.date) + lead
                    let current = lyrics.lineIndex(at: position)
                    VStack(alignment: .leading, spacing: large ? 24 : 18) {
                        ForEach(lyrics.lines) { line in
                            LyricLineText(
                                text: line.text,
                                phase: phase(of: line.index, current: current),
                                progress: line.index == current ? lyrics.progress(ofLine: line.index, at: position) : 0,
                                font: large ? .title.weight(.bold) : .title2.weight(.bold))
                                .id(line.index)
                                .onTapGesture { player.control(.seek(line.time)) }
                        }
                        Text(source).font(.caption).foregroundStyle(.secondary).padding(.top, 12)
                    }
                    .padding(large ? 24 : 16)
                    .padding(.bottom, 200)
                    .animation(.easeOut(duration: 0.3), value: current)
                    .onChange(of: current) { _, line in
                        guard let line else { return }
                        withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(line, anchor: UnitPoint(x: 0.5, y: 0.3)) }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .onAppear {
                if let line = lyrics.lineIndex(at: player.position(at: Date()) + lead) {
                    proxy.scrollTo(line, anchor: UnitPoint(x: 0.5, y: 0.3))
                }
            }
        }
    }

    private func phase(of index: Int, current: Int?) -> LyricLineText.Phase {
        guard let current else { return .upcoming }
        if index < current { return .sung }
        return index == current ? .current : .upcoming
    }
}

/// One line: sung lines faded, the current one filled up to how far it has been sung, the rest
/// waiting in a softer white.
private struct LyricLineText: View {
    enum Phase { case sung, current, upcoming }

    let text: String
    let phase: Phase
    let progress: Double
    let font: Font

    var body: some View {
        let shown = text.isEmpty ? "♪" : text
        Group {
            switch phase {
            case .sung:
                Text(shown).foregroundStyle(Color.white.opacity(0.28))
            case .upcoming:
                Text(shown).foregroundStyle(Color.white.opacity(0.5))
            case .current:
                let count = min(max(Int((Double(shown.count) * progress).rounded()), 0), shown.count)
                let cut = shown.index(shown.startIndex, offsetBy: count)
                let done = Text(String(shown[..<cut])).foregroundStyle(Color.white)
                let rest = Text(String(shown[cut...])).foregroundStyle(Color.white.opacity(0.5))
                Text("\(done)\(rest)")
            }
        }
        .font(font)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Lyrics on the whole screen, with the song and simple controls.
private struct FullLyricsView: View {
    let item: MediaItem?
    let lyrics: MusicService.SongLyrics?
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let state = player.state
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Artwork(url: state.artworkURL, size: 44, corner: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title).font(.headline).lineLimit(1)
                    Text(state.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button("Close", systemImage: "chevron.down") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            LyricsBody(lyrics: lyrics, message: lyrics == nil ? "No lyrics for this song." : nil, large: true)
            HStack(spacing: 44) {
                Button("Previous", systemImage: "backward.fill") { player.control(.previous) }
                    .font(.title2)
                Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.circle.fill" : "play.circle.fill") {
                    player.control(.toggle)
                }
                .font(.system(size: 56))
                .foregroundStyle(Color.appAccent)
                Button("Next", systemImage: "forward.fill") { player.control(.next) }
                    .font(.title2)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .padding(.vertical, 12)
        }
        .background(Color.surface.ignoresSafeArea())
        .preferredColorScheme(.dark)
        // A new song closes the full-screen lyrics of the old one.
        .onChange(of: state.videoId) { _, newValue in
            if newValue != item?.videoId { dismiss() }
        }
    }
}
