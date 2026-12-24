import MusicCore
import SwiftUI

/// The player scrolled down to its cards (Spotify's): the song, saving and Play stay at the top,
/// with how far the song is under them.
struct PlayerSlimBar: View {
    let item: MediaItem
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(SongColors.self) private var colors

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(music.shownTitle).font(.subheadline.bold()).lineLimit(1)
                    Text(music.shownArtist).font(.caption).foregroundStyle(Color.onTile).lineLimit(1)
                }
                Spacer(minLength: 0)
                SavePlayingSong(item: item, font: .title2)
                Button { music.playPause() } label: {
                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill").font(.title2)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.tap)
                .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                GeometryReader { geometry in
                    Rectangle().fill(.white)
                        .frame(width: geometry.size.width * min(max(player.position(at: context.date) / max(player.state.duration, 1), 0), 1))
                }
            }
            .frame(height: 2)
            .background(.white.opacity(0.2))
            .accessibilityHidden(true)
        }
        .background { (colors.card ?? Color.surface).ignoresSafeArea(edges: .top) }
    }
}
