import MusicCore
import SwiftUI

/// The mini player above the tab bar, painted in the song's colour (Spotify's); tap it for the
/// full player.
struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    @Environment(SongColors.self) private var colors
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    @State private var swipes = 0

    /// The last song played, offered when nothing is playing yet.
    private var resume: MediaItem? {
        guard player.state.title.isEmpty else { return nil }
        return music.resumePoint?.item ?? library.library.history.first?.item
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
            // VoiceOver: the song is one button that opens the player; the swipes are actions.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the player")
            .accessibilityAction { screens.showPlayer = true }
            .accessibilityAction(named: "Previous song") { player.control(.previous) }
            .accessibilityAction(named: "Next song") { music.skipToNext() }
            Spacer(minLength: 0)
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.fill" : "play.fill") {
                if resume != nil {
                    music.resume()
                } else {
                    player.control(.toggle)
                }
            }
            .font(.title3)
            Button("Next", systemImage: "forward.fill") { music.skipToNext() }
                .font(.body)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if let card = colors.card {
                Capsule().fill(card.opacity(0.92)).accessibilityHidden(true)
            }
        }
        .overlay(alignment: .bottom) { progress(state) }
        // The song's colours, for this bar, the player and the pages' glow.
        .task(id: resume?.thumbnail ?? state.artworkURL) { await colors.update(resume?.thumbnail ?? state.artworkURL) }
        .contentShape(Rectangle())
        .onTapGesture { screens.showPlayer = true }
        // Long-press for the song's menu (like, add to playlist, go to album…) without opening the player.
        .contextMenu {
            if !state.adShowing, let item = music.nowPlayingItem { ItemActions(item: item) }
        }
        // Swipe left for the next song, right for the previous one; a short swipe does nothing.
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { drag in
                guard resume == nil, abs(drag.translation.width) > 60,
                      abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                if drag.translation.width < 0 { music.skipToNext() } else { player.control(.previous) }
                swipes += 1
            }
        )
        .sensoryFeedback(.selection, trigger: swipes)
    }

    /// A thin line showing how far into the song it is.
    private func progress(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geometry in
                let fraction = state.duration > 0 ? min(player.position(at: context.date) / state.duration, 1) : 0
                Capsule().fill(Color.white.opacity(0.9)).frame(width: geometry.size.width * fraction, height: 2)
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 1)
        .opacity(state.duration > 0 && !state.adShowing ? 1 : 0)
    }
}
