import MusicCore
import SwiftUI

/// The lyrics card under the player (Spotify's Lyrics preview): the lines being sung on the song's
/// colour; a tap opens them full screen.
struct LyricsPreviewCard: View {
    let item: MediaItem?
    @Environment(SongColors.self) private var colors
    @Environment(MusicService.self) private var music
    @State private var lyrics: MusicService.SongLyrics?
    @State private var message: String?
    @State private var fullScreen = false
    @State private var picking = false
    @Environment(PlayerController.self) private var player
    @AppStorage("lyricsExtra") private var extraMode: LyricsExtraMode = .off
    @State private var extras: [Int: String] = [:]
    @State private var extrasNote: String?

    var body: some View {
        PlayerCard(title: "Lyrics preview", fill: colors.lyrics) {
            if let lyrics, !lyrics.instrumental {
                VStack(alignment: .leading, spacing: 18) {
                    LyricsPreviewLines(lyrics: lyrics, videoId: item?.videoId)
                    Button { fullScreen = true } label: {
                        Text("Show lyrics").font(.footnote.bold()).foregroundStyle(.black)
                            .padding(.horizontal, 16).frame(height: 34)
                            .background(.white, in: Capsule()).contentShape(Capsule().inset(by: -6))
                    }
                    .buttonStyle(.tap)
                }
            } else if let text = lyrics == nil ? message : "Instrumental" {
                VStack(alignment: .leading, spacing: 14) {
                    Text(text).foregroundStyle(Color.white.opacity(0.8))
                    HStack(spacing: 24) {
                        if let id = item?.videoId, LyricsChoices.isHidden(id) {
                            Button("Show them again") { music.hideLyrics(false, for: id) }
                        }
                        if item?.videoId != nil, LRCLIBClient.isEnabled, player.canStream {
                            Button("Other lyrics") { picking = true }
                        }
                    }
                    .font(.footnote.bold())
                    .buttonStyle(.tap)
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 120)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { if lyrics?.instrumental == false { fullScreen = true } }
        .fullScreenCover(isPresented: $fullScreen) {
            LyricsScreen(item: item, lyrics: lyrics, message: message, extras: extras, note: extrasNote, extraMode: $extraMode)
                // Clear, so the web page behind stays in the window and keeps playing.
                .presentationBackground(.clear)
        }
        .sheet(isPresented: $picking) { if let item { LyricsPicker(item: item) } }
        .task(id: "\(item?.videoId ?? "")|\(music.lyricsPicked)") { await load() }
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
            guard !Task.isCancelled, (music.nowPlayingItem ?? music.resumeSong)?.videoId == item.videoId else { return }
            lyrics = found
            if lyrics == nil {
                message = LyricsChoices.isHidden(item.videoId) ? "Lyrics are hidden for this song." : "No lyrics found for this song."
            }
        } catch {
            guard !Task.isCancelled else { return }
            message = "Lyrics did not load: \(PlayerController.describe(error))"
        }
    }
}

/// Four lines from the one being sung (the first four of lyrics with no times).
private struct LyricsPreviewLines: View {
    let lyrics: MusicService.SongLyrics
    let videoId: String?
    @Environment(PlayerController.self) private var player

    var body: some View {
        if let synced = lyrics.synced {
            TimelineView(.periodic(from: .now, by: 0.25)) { context in
                let position = player.position(at: context.date) + 0.15 - LyricsTiming.offset(for: videoId)
                let current = synced.lineIndex(at: position)
                let first = min(current ?? 0, max(synced.lines.count - 4, 0))
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(synced.lines.dropFirst(first).prefix(4)) { line in
                        text(line.text, sung: current.map { line.index <= $0 } ?? false)
                    }
                }
                .animation(.easeOut(duration: 0.3), value: current)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(lyrics.indexedLines.lazy.filter { !$0.text.isEmpty }.prefix(4))) { text($0.text, sung: true) }
            }
        }
    }

    private func text(_ line: String, sung: Bool) -> some View {
        Text(line.isEmpty ? "♪" : line)
            .font(.system(size: 24, weight: .bold))
            .foregroundStyle(sung ? Color.white : Color.black.opacity(0.7))
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SongColors {
    /// The lyrics' own shade: the song's colour a little lighter, so black waiting lines read on it.
    var lyrics: Color { (card ?? Color.gray).mix(with: .white, by: 0.22) }
}

extension MusicService.SongLyrics {
    /// Lines to put on a card (not an instrumental).
    var canShare: Bool { !instrumental && !LyricsShare.lines(synced: synced, plain: plain).isEmpty }
}

/// Timed lyrics when there are any, else plain text, else a message or a spinner.
struct LyricsBody: View {
    let lyrics: MusicService.SongLyrics?
    let message: String?
    @Binding var showTiming: Bool
    let videoId: String?
    var extras: [Int: String] = [:]
    var note: String?
    @AppStorage(LyricsExtraMode.aloneKey) private var extraAlone = false
    static let lineFont = Font.system(size: 25, weight: .bold)

    var body: some View {
        if let lyrics, let synced = lyrics.synced {
            SyncedLyricsView(lyrics: synced, source: lyrics.source, showTiming: $showTiming, videoId: videoId, extras: extras, note: note)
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
                                    .font(Self.lineFont)
                                    .lineSpacing(6)
                                    .textSelection(.enabled)
                            } else {
                                // Each line with its pronunciation or translation under it.
                                ForEach(lyrics.indexedLines) { line in
                                    VStack(alignment: .leading, spacing: 2) {
                                        let extra = extras[line.index]
                                        Text(extraAlone ? extra ?? line.text : line.text)
                                            .font(Self.lineFont)
                                        if let extra, !extraAlone {
                                            Text(extra).font(.title3).foregroundStyle(.secondary)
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
                .padding(24)
                .padding(.bottom, lyrics == nil ? 0 : 24)
            }
        }
    }
}

/// Timed lyrics, line by line (Spotify's): the line being sung turns white and sits in the upper
/// part of the view; lines still to come wait in black; tap a line to jump
/// there. Whole lines stay in step where word-by-word filling drifted.
struct SyncedLyricsView: View {
    let lyrics: SyncedLyrics
    let source: String
    /// The earlier/later buttons, opened from the lyrics' menu.
    @Binding var showTiming: Bool
    var videoId: String?
    /// A pronunciation or translation under each line, by line index.
    var extras: [Int: String] = [:]
    var note: String?
    @Environment(PlayerController.self) private var player
    /// Akshat's correction for this song: positive shows the lines later.
    @State private var offset: Double = 0
    @AppStorage(LyricsExtraMode.aloneKey) private var extraAlone = false

    /// Lines light up this far ahead of their stamp, so they start as the singing does.
    private let lead: TimeInterval = 0.15

    var body: some View {
        timedLines
            .overlay(alignment: .bottomTrailing) { if showTiming { timingControl } }
            .task(id: videoId) { offset = LyricsTiming.offset(for: videoId) }
    }

    /// Earlier/later nudges, kept per song.
    private var timingControl: some View {
        HStack(spacing: 0) {
                Button { nudge(-0.25) } label: {
                    Label("Earlier", systemImage: "minus").frame(width: 44, height: 44)
                }
                Button { nudge(-offset) } label: {
                    Text(offset == 0 ? "In time" : String(format: "%+.2f s", offset))
                        .font(.caption.monospacedDigit())
                        .frame(minWidth: 64, minHeight: 44)
                }
                .accessibilityLabel("Lyrics timing")
                .accessibilityValue(offset == 0 ? "In time" : String(format: "%+.2f seconds", offset))
                .accessibilityHint(offset == 0 ? "" : "Resets the timing")
                Button { nudge(0.25) } label: {
                    Label("Later", systemImage: "plus").frame(width: 44, height: 44)
                }
            Button {
                withAnimation(.easeOut(duration: 0.2)) { showTiming = false }
            } label: {
                Label("Hide timing", systemImage: "xmark").frame(width: 44, height: 44)
            }
            .foregroundStyle(Color.secondary)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.tap)
        .font(.footnote.weight(.semibold))
        .background(Color.surfaceRaised.opacity(0.92), in: Capsule())
        // A tap beside a button must not reach the line behind it.
        .contentShape(Capsule())
        .onTapGesture {}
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
                    VStack(alignment: .leading, spacing: 22) {
                        ForEach(lyrics.lines) { line in
                            LyricLineText(
                                text: extraAlone ? extras[line.index] ?? line.text : line.text,
                                phase: phase(of: line.index, current: current),
                                font: LyricsBody.lineFont,
                                extra: extraAlone ? nil : extras[line.index],
                                extraFont: .title3.weight(.medium))
                                .id(line.index)
                                .onTapGesture { player.control(.seek(max(line.time + offset, 0))) }
                                .accessibilityAddTraits(.isButton)
                                .accessibilityHint("Plays from this line")
                        }
                        Text(note.map { "\(source) · \($0)" } ?? source).font(.caption).foregroundStyle(.secondary).padding(.top, 12)
                    }
                    .padding(24)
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

/// One line on the song's colour (Spotify's): white once sung, black while it waits.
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
                    .foregroundStyle(phase == .upcoming ? Color.black.opacity(0.6) : Color.white.opacity(0.85))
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
                Text(shown).foregroundStyle(Color.white.opacity(0.9))
            case .upcoming:
                Text(shown).foregroundStyle(Color.black.opacity(0.7))
            case .current:
                Text(shown).foregroundStyle(Color.white)
            }
        }
        .font(font)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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
