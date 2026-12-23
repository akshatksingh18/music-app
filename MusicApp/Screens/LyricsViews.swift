import MusicCore
import SwiftUI

/// The song's lyrics in place of the artwork: timed lines that follow the song, or plain text.
/// The expand button opens them full screen.
struct LyricsPanel: View {
    let item: MediaItem?
    @Environment(SongColors.self) private var colors
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @State private var lyrics: MusicService.SongLyrics?
    @State private var message: String?
    @State private var fullScreen = false
    @State private var sharing = false
    @AppStorage("lyricsExtra") private var extraMode: LyricsExtraMode = .off
    @State private var extras: [Int: String] = [:]
    @State private var extrasNote: String?

    var body: some View {
        LyricsBody(lyrics: lyrics, message: message, large: false, videoId: item?.videoId, extras: extras, note: extrasNote)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Spotify's lyrics card: painted in the song's colour.
            .background(colors.card ?? Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 12))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(alignment: .topTrailing) {
                if let lyrics {
                    HStack(spacing: 8) {
                        if !lyrics.instrumental {
                            LyricsExtraMenu(lyrics: lyrics, mode: $extraMode)
                        }
                        if lyrics.canShare {
                            Button("Share lyrics", systemImage: "square.and.arrow.up") { sharing = true }
                        }
                        Button("Full screen", systemImage: "arrow.up.left.and.arrow.down.right") { fullScreen = true }
                    }
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(CircleIconStyle())
                    .padding(8)
                }
            }
            .fullScreenCover(isPresented: $fullScreen) { FullLyricsView(item: item, lyrics: lyrics, message: message, extras: extras, note: extrasNote) }
            .sheet(isPresented: $sharing) {
                if let lyrics {
                    LyricsShareView(lyrics: lyrics, title: music.shownTitle, artist: music.shownArtist, artworkURL: player.state.artworkURL)
                }
            }
            .task(id: item?.videoId) { await load() }
            .modifier(LyricsExtrasLoader(lyrics: lyrics, videoId: item?.videoId, mode: extraMode, extras: $extras, note: $extrasNote))
    }

    private func load() async {
        lyrics = nil
        message = nil
        guard let item else {
            message = "Nothing playing."
            return
        }
        do {
            let found = try await music.songLyrics(for: item)
            // Another song came on meanwhile: these are not its lyrics.
            guard !Task.isCancelled, music.nowPlayingItem?.videoId == item.videoId else { return }
            lyrics = found
            if lyrics == nil { message = "No lyrics found for this song." }
        } catch {
            guard !Task.isCancelled else { return }
            message = "Lyrics did not load: \(PlayerController.describe(error))"
        }
    }
}

/// The small round buttons over the lyrics.
private struct CircleIconStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 34, height: 34)
            .foregroundStyle(Color.primary)
            .background(Color.surfaceRaised, in: Circle())
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(Circle())
    }
}

extension MusicService.SongLyrics {
    /// Lines to put on a card (not an instrumental).
    var canShare: Bool { !instrumental && !LyricsShare.lines(synced: synced, plain: plain).isEmpty }
}

/// Timed lyrics when there are any, else plain text, else a message or a spinner.
private struct LyricsBody: View {
    let lyrics: MusicService.SongLyrics?
    let message: String?
    let large: Bool
    let videoId: String?
    var extras: [Int: String] = [:]
    var note: String?
    @AppStorage(LyricsExtraMode.aloneKey) private var extraAlone = false

    var body: some View {
        if let lyrics, let synced = lyrics.synced {
            SyncedLyricsView(lyrics: synced, source: lyrics.source, large: large, videoId: videoId, extras: extras, note: note)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let lyrics {
                        if lyrics.instrumental {
                            Text("Instrumental").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        } else {
                            Text("These lyrics are not timed to the song.").font(.caption).foregroundStyle(.secondary)
                            if extras.isEmpty {
                                Text(lyrics.plain ?? "")
                                    .font(large ? .title2.weight(.bold) : .title3.weight(.semibold))
                                    .lineSpacing(6)
                                    .textSelection(.enabled)
                            } else {
                                // Each line with its pronunciation or translation under it.
                                ForEach(lyrics.indexedLines) { line in
                                    VStack(alignment: .leading, spacing: 2) {
                                        let extra = extras[line.index]
                                        Text(extraAlone ? extra ?? line.text : line.text)
                                            .font(large ? .title2.weight(.bold) : .title3.weight(.semibold))
                                        if let extra, !extraAlone {
                                            Text(extra).font(large ? .title3 : .body).foregroundStyle(.secondary)
                                        }
                                    }
                                    .textSelection(.enabled)
                                }
                            }
                        }
                        Text(note.map { "\(lyrics.source) · \($0)" } ?? lyrics.source).font(.caption).foregroundStyle(.secondary)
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

/// Timed lyrics, line by line (Spotify's and Apple Music's): the line being sung lights up whole
/// and sits in the upper part of the view; lines already sung fade above it; tap a line to jump
/// there. Whole lines stay in step where word-by-word filling drifted.
struct SyncedLyricsView: View {
    let lyrics: SyncedLyrics
    let source: String
    var large = false
    var videoId: String?
    /// A pronunciation or translation under each line, by line index.
    var extras: [Int: String] = [:]
    var note: String?
    @Environment(PlayerController.self) private var player
    /// Akshat's correction for this song: positive shows the lines later.
    @State private var offset: Double = 0
    @State private var showTiming = false
    @AppStorage(LyricsExtraMode.aloneKey) private var extraAlone = false

    /// Lines light up this far ahead of their stamp, so they start as the singing does.
    private let lead: TimeInterval = 0.15

    var body: some View {
        timedLines
            .overlay(alignment: .bottomTrailing) { timingControl }
            .task(id: videoId) { offset = LyricsTiming.offset(for: videoId) }
    }

    /// A small button that opens earlier/later nudges, kept per song.
    private var timingControl: some View {
        HStack(spacing: 0) {
            if showTiming {
                Button("Earlier", systemImage: "minus") { nudge(-0.25) }
                    .frame(width: 40, height: 36)
                Button { nudge(-offset) } label: {
                    Text(offset == 0 ? "In time" : String(format: "%+.2f s", offset))
                        .font(.caption.monospacedDigit())
                        .frame(minWidth: 64)
                }
                .accessibilityLabel("Lyrics timing")
                .accessibilityValue(offset == 0 ? "In time" : String(format: "%+.2f seconds", offset))
                .accessibilityHint(offset == 0 ? "" : "Resets the timing")
                Button("Later", systemImage: "plus") { nudge(0.25) }
                    .frame(width: 40, height: 36)
            }
            Button(showTiming ? "Hide timing" : "Lyrics timing", systemImage: "timer") {
                withAnimation(.easeOut(duration: 0.2)) { showTiming.toggle() }
            }
            .frame(width: 36, height: 36)
            .foregroundStyle(offset == 0 ? Color.secondary : Color.appAccent)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .font(.footnote.weight(.semibold))
        .background(Color.surfaceRaised.opacity(0.92), in: Capsule())
        .padding(10)
    }

    private func nudge(_ change: Double) {
        offset = min(max(offset + change, -5), 5)
        LyricsTiming.set(offset, for: videoId)
    }

    private var timedLines: some View {
        ScrollViewReader { proxy in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 0.1)) { context in
                    let position = player.position(at: context.date) + lead - offset
                    let current = lyrics.lineIndex(at: position)
                    VStack(alignment: .leading, spacing: large ? 24 : 18) {
                        ForEach(lyrics.lines) { line in
                            LyricLineText(
                                text: extraAlone ? extras[line.index] ?? line.text : line.text,
                                phase: phase(of: line.index, current: current),
                                font: large ? .title.weight(.bold) : .title2.weight(.bold),
                                extra: extraAlone ? nil : extras[line.index],
                                extraFont: large ? .title3.weight(.medium) : .body.weight(.medium))
                                .id(line.index)
                                .onTapGesture { player.control(.seek(max(line.time + offset, 0))) }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityHint("Plays from this line")
                        }
                        Text(note.map { "\(source) · \($0)" } ?? source).font(.caption).foregroundStyle(.secondary).padding(.top, 12)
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
                if let line = lyrics.lineIndex(at: player.position(at: Date()) + lead - offset) {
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

/// One line on the song's colour (Spotify's): sung lines faded white, the current one bright
/// white, the rest waiting in dark.
private struct LyricLineText: View {
    enum Phase { case sung, current, upcoming }

    let text: String
    let phase: Phase
    let font: Font
    var extra: String?
    var extraFont: Font = .body

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            line
            if let extra {
                Text(extra)
                    .font(extraFont)
                    .foregroundStyle(phase == .upcoming ? Color.black.opacity(0.45) : Color.white.opacity(phase == .current ? 0.75 : 0.35))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var line: some View {
        let shown = text.isEmpty ? "♪" : text
        Group {
            switch phase {
            case .sung:
                Text(shown).foregroundStyle(Color.white.opacity(0.5))
            case .upcoming:
                Text(shown).foregroundStyle(Color.black.opacity(0.62))
            case .current:
                Text(shown).foregroundStyle(Color.white)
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
    let message: String?
    var extras: [Int: String] = [:]
    var note: String?
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(SongColors.self) private var colors
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false

    var body: some View {
        let state = player.state
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Artwork(url: state.artworkURL, size: 44, corner: 6)
                VStack(alignment: .leading, spacing: 2) {
                    Text(music.shownTitle).font(.headline).lineLimit(1)
                    Text(music.shownArtist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if let lyrics, lyrics.canShare {
                    Button("Share lyrics", systemImage: "square.and.arrow.up") { sharing = true }
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                Button("Close", systemImage: "chevron.down") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .frame(width: 44, height: 44)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            LyricsBody(lyrics: lyrics, message: message, large: true, videoId: item?.videoId,
                       extras: extras, note: note)
            HStack(spacing: 44) {
                Button("Previous", systemImage: "backward.fill") { music.skipToPrevious() }
                    .font(.title2)
                Button {
                    music.playPause()
                } label: {
                    Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 62, height: 62)
                        .background(Color.white, in: Circle())
                }
                .accessibilityLabel(state.isPlaying ? "Pause" : "Play")
                Button("Next", systemImage: "forward.fill") { music.skipToNext() }
                    .font(.title2)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.plain)
            .padding(.vertical, 12)
        }
        .background { (colors.card ?? Color.surfaceRaised).ignoresSafeArea() }
        .preferredColorScheme(.dark)
        // The screen stays on while a song plays here, as in Car mode.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = state.isPlaying }
        .onChange(of: state.isPlaying) { _, playing in UIApplication.shared.isIdleTimerDisabled = playing }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $sharing) {
            if let lyrics {
                LyricsShareView(lyrics: lyrics, title: music.shownTitle, artist: music.shownArtist, artworkURL: state.artworkURL)
            }
        }
    }
}

/// Per-song lyrics timing corrections, kept on the phone.
enum LyricsTiming {
    private static let key = "lyricsOffsets"

    static func offset(for videoId: String?) -> Double {
        guard let videoId else { return 0 }
        return (UserDefaults.standard.dictionary(forKey: key)?[videoId] as? Double) ?? 0
    }

    static func set(_ offset: Double, for videoId: String?) {
        guard let videoId else { return }
        var all = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        if offset == 0 {
            all.removeValue(forKey: videoId)
        } else {
            all[videoId] = offset
        }
        UserDefaults.standard.set(all, forKey: key)
    }
}
