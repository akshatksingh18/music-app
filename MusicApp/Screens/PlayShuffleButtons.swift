import MusicCore
import SwiftUI

struct PlayShuffleButtons: View {
    let list: [MediaItem]
    let name: String
    /// The list itself, noted for Home's Jump back in.
    var source: MediaItem?
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let playable = library.library.playable(list)
        VStack(alignment: .leading, spacing: 8) {
            // Spotify's row: download and Smart shuffle on the left, shuffle and a big play button
            // on the right.
            HStack(spacing: 18) {
                DownloadButton(tracks: list, listId: source?.browseId)
                if source?.browseId?.hasPrefix("phone:") ?? false {
                    Button("Smart shuffle", systemImage: "sparkles") { music.smartShuffle.toggle() }
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .buttonStyle(.plain)
                        .foregroundStyle(music.smartShuffle ? Color.appAccent : Color.secondary)
                        .accessibilityValue(music.smartShuffle ? "On" : "Off")
                        .accessibilityHint("Mixes suggested songs into shuffles")
                }
                Spacer()
                Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: list, name: name, source: source) }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(Color.appAccent)
                    .buttonStyle(.plain)
                PlayCircleButton { music.play(list: playable, startingAt: 0, name: name, source: source) }
            }
            // A phone list played in order part way: carry on from the song it was at.
            if let index = music.listProgress.continueIndex(inList: source?.browseId, items: playable) {
                Button {
                    music.play(list: playable, startingAt: index, name: name, source: source)
                } label: {
                    Label("Continue: \(playable[index].title)", systemImage: "arrow.uturn.forward").lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(Color.appAccent)
            }
        }
        .padding(.bottom, 10)
        .disabled(list.isEmpty)
    }
}
