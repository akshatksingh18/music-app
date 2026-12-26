import MusicCore
import SwiftUI

/// A list page's row of buttons (Spotify's): a peek at its cover, download and more on the left,
/// shuffle and the big play button on the right.
struct PlayShuffleButtons<Options: View>: View {
    let list: [MediaItem]
    let name: String
    /// The list itself, noted for Home's Jump back in.
    var source: MediaItem?
    /// What ⋯ offers first.
    @ViewBuilder var options: () -> Options
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    private var head: OptionHead {
        let songs = MusicService.songs(list.count)
        guard let playlist = source?.phonePlaylistId.flatMap({ library.playlist($0) }) else {
            return OptionHead(name, detail: songs, cover: list.first?.thumbnail)
        }
        return OptionHead(playlist, detail: songs)
    }

    var body: some View {
        let playable = library.library.playable(list)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 18) {
                PeekCover(url: list.first?.thumbnail)
                DownloadButton(tracks: list, listId: source?.browseId).disabled(list.isEmpty)
                OptionsButton(head) {
                    options()
                    Group {
                        if source?.browseId?.hasPrefix("phone:") ?? false {
                            @Bindable var music = music
                            Toggle("Smart shuffle", systemImage: "sparkles", isOn: $music.smartShuffle)
                        }
                        QueueSongsButtons(songs: list, name: name).disabled(list.isEmpty)
                    }
                } label: { MoreLabel() }
                .accessibilityLabel("More")
                Spacer()
                ShuffleButton { music.shuffle(list: list, name: name, source: source) }.disabled(list.isEmpty)
                PlayCircleButton(source: PlaySource(name: name, list: source)) { music.play(list: playable, startingAt: 0, name: name, source: source) }.disabled(list.isEmpty)
            }
            // A phone list played in order part way: carry on from the song it was at.
            if let index = music.listProgress.continueIndex(inList: source?.browseId, items: playable) {
                Button {
                    music.play(list: playable, startingAt: index, name: name, source: source)
                } label: {
                    Label("Continue: \(playable[index].title)", systemImage: "arrow.uturn.forward").lineLimit(1)
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.appAccent)
                .frame(minHeight: 32)
            }
        }
        .buttonStyle(.tap)
        .padding(.bottom, 8)
    }
}

extension PlayShuffleButtons where Options == EmptyView {
    init(list: [MediaItem], name: String, source: MediaItem? = nil) {
        self.init(list: list, name: name, source: source) { EmptyView() }
    }
}

/// The list's cover small, first in its row of buttons.
struct PeekCover: View {
    let url: URL?

    var body: some View {
        Artwork(url: url, size: 38, corner: 0)
            .frame(width: 30, height: 38)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .overlay { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.white.opacity(0.35), lineWidth: 1.5) }
            .accessibilityHidden(true)
    }
}

struct MoreLabel: View {
    var body: some View {
        Image(systemName: "ellipsis").font(.title2).foregroundStyle(Color.secondary)
            .frame(minWidth: 30, minHeight: 44).contentShape(TapArea())
    }
}

struct ShuffleButton: View {
    var label = "Shuffle"
    let action: () -> Void

    var body: some View {
        Button(label, systemImage: "shuffle", action: action)
            .labelStyle(.iconOnly)
            .font(.title2.weight(.medium))
            .foregroundStyle(Color.appAccent)
            .frame(minHeight: 44)
            .buttonStyle(.tap)
    }
}

/// A list page's find field, over its cover and out of sight until pulled down (Spotify's).
struct HiddenFind: ViewModifier {
    let proxy: ScrollViewProxy
    let hides: Bool
    @State private var done = false

    func body(content: Content) -> some View {
        content.id(Self.top).onAppear {
            guard hides, !done else { return }
            done = true
            Task { @MainActor in proxy.scrollTo(Self.top, anchor: .top) }
        }
    }

    static let top = "list-top"
}
