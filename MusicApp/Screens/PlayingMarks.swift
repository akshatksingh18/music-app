import MusicCore
import SwiftUI

/// A song's or list's name, teal while it is the one playing or paused (Spotify's green).
struct PlayingTitle: View {
    let title: String
    var isCurrent = false
    var source: PlaySource?
    @Environment(MusicService.self) private var music

    init(_ title: String, isCurrent: Bool = false, source: PlaySource? = nil) {
        self.title = title
        self.isCurrent = isCurrent
        self.source = source
    }

    /// A song by its ID, a list or artist by its page; `isCurrent` decides when given.
    init(_ item: MediaItem, isCurrent: Bool? = nil) {
        title = item.title
        self.isCurrent = isCurrent ?? false
        if isCurrent == nil { self.item = item }
    }

    private var item: MediaItem?

    var body: some View {
        let now = isCurrent || (item.map { music.isNow($0) } ?? false) || (source.map { music.isFrom($0) } ?? false)
        Text(title).foregroundStyle(now ? Color.appAccent : .primary)
    }
}

/// The moving bars at the end of a Home tile whose list is playing; still while paused.
struct PlayingMark: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music

    var body: some View {
        if music.isNow(item) {
            Image(systemName: "waveform")
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: music.isPlaying)
                .font(.footnote.bold())
                .foregroundStyle(Color.appAccent)
                .padding(.trailing, 10)
                .accessibilityLabel(music.isPlaying ? "Playing" : "Paused")
        }
    }
}

/// The E before the line under an explicit song's or album's name.
struct ExplicitMark: View {
    @ScaledMetric(relativeTo: .footnote) private var side: CGFloat = 14

    var body: some View {
        Text("E").font(.system(size: side * 0.65, weight: .bold)).foregroundStyle(.black)
            .frame(width: side, height: side)
            .background(Color.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 2))
            .accessibilityLabel("Explicit")
    }
}

/// Before the line under a list's name: its songs are on the phone.
struct ListDownloadMark: View {
    let listId: String?
    @Environment(PlayerController.self) private var player

    var body: some View {
        if player.downloads.holds(listId) {
            Image(systemName: "arrow.down.circle.fill")
                .font(.caption2).foregroundStyle(Color.appAccent)
                .accessibilityLabel("Downloaded")
        }
    }
}
