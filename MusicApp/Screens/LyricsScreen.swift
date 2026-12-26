import MusicCore
import SwiftUI

/// Lyrics on the whole screen (Spotify's): the song's flat colour, the name in the middle of the
/// top, the bar and Play at the bottom; translation and timing are under ⋯.
struct LyricsScreen: View {
    let item: MediaItem?
    let lyrics: MusicService.SongLyrics?
    let message: String?
    var extras: [Int: String] = [:]
    var note: String?
    @Binding var extraMode: LyricsExtraMode
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(SongColors.self) private var colors
    @Environment(\.dismiss) private var dismiss
    @State private var sharing = false
    @State private var picking = false
    @State private var showTiming = false
    @State private var scrubbing: Double?

    var body: some View {
        let state = player.state
        VStack(spacing: 0) {
            header
            LyricsBody(lyrics: lyrics, message: message, showTiming: $showTiming, videoId: item?.videoId, extras: extras, note: note)
                // Lines fade out under the song's name and above the controls.
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 24)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 24)
                    }
                }
            controls(state)
        }
        .background { colors.lyrics.ignoresSafeArea() }
        .preferredColorScheme(.dark)
        // The screen stays on while a song plays here, as in Car mode.
        .onAppear { UIApplication.shared.isIdleTimerDisabled = state.isPlaying }
        .onChange(of: state.isPlaying) { _, playing in UIApplication.shared.isIdleTimerDisabled = playing }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $picking) { if let item { LyricsPicker(item: item) } }
        .sheet(isPresented: $sharing) {
            if let lyrics {
                LyricsShareView(lyrics: lyrics, title: music.shownTitle, artist: music.shownArtist, artworkURL: state.artworkURL)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Button("Close", systemImage: "chevron.down") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
                .buttonStyle(.tap)
            VStack(spacing: 2) {
                Text(music.shownTitle).font(.footnote.bold()).lineLimit(1)
                Text(music.shownArtist).font(.footnote).foregroundStyle(Color.white.opacity(0.85)).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            OptionsButton(OptionHead(music.shownTitle, detail: "Lyrics")) {
                if let lyrics {
                    if !lyrics.instrumental { LyricsExtraMenu(lyrics: lyrics, mode: $extraMode) }
                    if lyrics.synced != nil {
                        Button("Lyrics timing", systemImage: "timer") {
                            withAnimation(.easeOut(duration: 0.2)) { showTiming = true }
                        }
                    }
                    if lyrics.canShare { Button("Share lyrics", systemImage: "square.and.arrow.up") { sharing = true } }
                }
                if item?.videoId != nil, LRCLIBClient.isEnabled, player.canStream {
                    Button("Other lyrics", systemImage: "text.magnifyingglass") { picking = true }
                }
                if let id = item?.videoId, lyrics != nil {
                    Button("Wrong lyrics: hide them", systemImage: "eye.slash") {
                        music.hideLyrics(true, for: id)
                        dismiss()
                    }
                }
            } label: {
                Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .tint(.white)
            .accessibilityLabel("Lyrics options")
            .disabled(lyrics == nil && !(LRCLIBClient.isEnabled && player.canStream))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
    }

    private func controls(_ state: PlaybackState) -> some View {
        VStack(spacing: 4) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !music.isPlaying)) { context in
                let length = max(state.duration, 1)
                PlayerScrubber(position: scrubbing ?? min(player.position(at: context.date), length), length: length,
                               enabled: state.duration > 0 && !state.adShowing, scrubbing: $scrubbing) { player.control(.seek($0)) }
            }
            HStack {
                Color.clear.frame(width: 44, height: 44)
                Spacer()
                Button("Previous", systemImage: "backward.end.fill") { music.skipToPrevious() }
                Spacer()
                PlayingButton()
                Spacer()
                Button("Next", systemImage: "forward.end.fill") { music.skipToNext() }
                Spacer()
                Button("Share lyrics", systemImage: "square.and.arrow.up") { sharing = true }
                    .font(.title3)
                    .frame(width: 44, height: 44)
                    .disabled(lyrics?.canShare != true)
            }
            .font(.title2)
            .labelStyle(.iconOnly)
            .buttonStyle(.tap)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    }
}
