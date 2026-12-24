import MusicCore
import SwiftUI

/// Home's Made for you shelf: lists made on the phone from what was played and liked (On
/// repeat, Discover, artist mixes, Rediscover, years ago, Forgotten favourites).
struct MadeForYouShelf: View {
    /// Two to a row on a page of its own, in place of Home's sideways shelf.
    var asPage = false
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    /// The artist mixes' colours in turn, so no two neighbours match.
    private static let radioHues: [Double] = [192, 262, 8, 168, 285]

    var body: some View {
        let history = library.library.history
        let now = Date()
        let radios = Mixes.artistRadios(history: history, now: now)
        let onRepeat = Mixes.onRepeat(history: history, now: now)
        let rediscover = Mixes.rediscover(history: history, now: now)
        let timeMix = Mixes.forThisTime(history: history, now: now)
        let forgotten = library.library.playable(Mixes.forgotten(liked: library.library.liked, history: history, now: now))
        // Spotify Wrapped's Time Machine: this month one to five years back.
        let yearsAgo = library.library.yearsAgo(now: now).map { ($0, library.library.playable($0.month.songs.map(\.item).filter { $0.videoId != nil })) }
            .filter { $0.1.count >= 5 }
        let recentlyLiked = library.library.playable(Mixes.recentlyLiked(library.library.liked))
        let discover = library.library.playable(music.discover?.items ?? [])
        // Spotify Wrapped's discoveries: songs first played in the last 30 days.
        let newFinds = library.library.playable(library.library.newSongs(days: 30, now: now).map(\.item))
        if !radios.isEmpty || onRepeat.count >= 3 || rediscover.count >= 3 || timeMix != nil || forgotten.count >= 5
            || !yearsAgo.isEmpty || recentlyLiked.count >= 5 || discover.count >= 5 || newFinds.count >= 5 {
            if !asPage { SectionHeader("Made for you") }
            shelf {
                if let timeMix {
                    MixCard(title: timeMix.title, hue: 205, subtitle: "What you play around this time", items: timeMix.items) {
                        music.shuffle(list: timeMix.items, name: timeMix.title)
                    }
                }
                if onRepeat.count >= 3 {
                    MixCard(title: "On repeat", hue: 345, subtitle: "\(onRepeat.count) songs you play most", items: onRepeat) {
                        music.play(list: onRepeat, startingAt: 0, name: "On repeat")
                    }
                }
                if discover.count >= 5 {
                    MixCard(title: "Discover", hue: 150, subtitle: "\(discover.count) songs new to you, this week", items: discover,
                            note: Mixes.discoverBasis(music.discover?.seeds ?? []),
                            renew: { Task { await music.loadDiscover(fresh: true) } }) {
                        music.play(list: discover, startingAt: 0, name: "Discover")
                    }
                }
                if newFinds.count >= 5 {
                    MixCard(title: "New finds", hue: 28, subtitle: "\(MusicService.songs(newFinds.count)) first heard in 30 days", items: newFinds) {
                        music.play(list: newFinds, startingAt: 0, name: "New finds")
                    }
                }
                if recentlyLiked.count >= 5 {
                    MixCard(title: "Recently liked", hue: 322, subtitle: "Your \(recentlyLiked.count) newest likes", items: recentlyLiked) {
                        music.play(list: recentlyLiked, startingAt: 0, name: "Recently liked")
                    }
                }
                ForEach(Array(radios.enumerated()), id: \.element.id) { index, radio in
                    MixCard(title: radio.title, hue: Self.radioHues[index % Self.radioHues.count], subtitle: radio.subtitle, artwork: radio.artwork(size: 400)) {
                        music.play(radio, from: radio.title)
                    }
                }
                if rediscover.count >= 3 {
                    MixCard(title: "Rediscover", hue: 214, subtitle: "Played before, not lately", items: rediscover) {
                        music.shuffle(list: rediscover, name: "Rediscover")
                    }
                }
                ForEach(yearsAgo, id: \.0.years) { entry in
                    let (back, songs) = entry
                    MixCard(title: back.title, hue: 45, subtitle: "Your top songs, \(back.month.title)", items: songs) {
                        music.play(list: songs, startingAt: 0, name: back.title)
                    }
                }
                if forgotten.count >= 5 {
                    MixCard(title: "Forgotten favourites", hue: 300, subtitle: "Liked, not played lately", items: forgotten) {
                        music.play(list: forgotten, startingAt: 0, name: "Forgotten favourites")
                    }
                }
            }
        } else if asPage {
            ContentUnavailableView("Made for you", systemImage: "sparkles",
                                   description: Text("Play and like some songs, and mixes made from them appear here."))
        }
    }

    @ViewBuilder
    private func shelf<Cards: View>(@ViewBuilder _ cards: @escaping () -> Cards) -> some View {
        if asPage {
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .top), GridItem(.flexible(), alignment: .top)], spacing: 24) { cards() }
                .padding(.top, 12)
        } else {
            SideShelf(content: cards)
        }
    }
}

/// A list made on the phone, as a poster: its own colour, its name and a tilted cover.
struct MixCard: View {
    let title: String
    /// The poster's colour.
    let hue: Double
    let subtitle: String
    /// The mix's songs, when known: a long press offers shuffle, queue and save.
    let items: [MediaItem]
    /// Shown atop the long-press menu (what the mix grew from).
    let note: String?
    /// New picks: makes the mix again from other songs.
    let renew: (() -> Void)?
    let action: () -> Void
    private let artwork: URL?

    /// `artwork` defaults to the first song's.
    init(title: String, hue: Double, subtitle: String, artwork: URL? = nil, items: [MediaItem] = [], note: String? = nil,
         renew: (() -> Void)? = nil, action: @escaping () -> Void) {
        self.title = title
        self.hue = hue
        self.subtitle = subtitle
        self.items = items
        self.note = note
        self.renew = renew
        self.action = action
        self.artwork = artwork ?? items.first?.artwork(size: 400)
    }
    @Environment(MusicService.self) private var music

    private static let side: CGFloat = 143

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                TilePaint(hue: hue)
                    .frame(width: Self.side, height: Self.side)
                    .overlay(alignment: .bottomTrailing) {
                        Artwork(url: artwork, size: 84, corner: 5)
                            .shadow(color: .black.opacity(0.45), radius: 7, y: 4)
                            .rotationEffect(.degrees(18))
                            .offset(x: 16, y: 14)
                    }
                    .overlay(alignment: .topLeading) {
                        Text(title)
                            .font(.title3.bold())
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .multilineTextAlignment(.leading)
                            .padding(12)
                            // The name stays clear of the cover; the caption below keeps growing.
                            .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accessibilityHidden(true)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: Self.side, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title), \(subtitle)")
        }
        .buttonStyle(.tap)
        .contextMenu {
            if let note {
                Text(note)
            }
            if let renew {
                Button("New picks", systemImage: "arrow.clockwise", action: renew)
            }
            if !items.isEmpty {
                Button("Play", systemImage: "play.fill", action: action)
                Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: items, name: title) }
                QueueSongsButtons(songs: items, name: title)
                SaveAsPlaylistButton(name: title, items: items)
            }
        }
    }
}
