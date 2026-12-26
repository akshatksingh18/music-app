import MusicCore
import SwiftUI

/// Liked songs: find, sort, play and shuffle. In Library's Songs and on its own page.
struct LikedSongsList: View {
    /// Its own page, scrolled past the find field at first; nil inside Library.
    var page: ScrollViewProxy?
    /// Whether a filter leaves songs out, told to that page.
    var narrowed: Binding<Bool>?
    enum Order: String, CaseIterable { case recent = "Recently liked", title = "Title", artist = "Artist", plays = "Most played", played = "Recently played" }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @State private var filter = ""
    @AppStorage("sort.liked") private var order: Order = .recent
    @State private var downloadedOnly = false
    @State private var notPlayedOnly = false
    /// An artist chip picked: only their liked songs show.
    @State private var artist: String?
    /// Select songs: rows pick instead of playing, for the actions bar.
    @State private var picking = false
    @State private var picked = Set<String>()

    var body: some View {
        let all = library.library.liked
        let liked = sorted(all)
        if all.isEmpty {
            if page != nil { Text("Liked songs").font(.title.bold()).padding(.top, 24) }
            ContentUnavailableView("No liked songs yet", systemImage: "heart",
                                   description: Text("Use the plus in the player or Save to liked songs in any song's menu, or import them from Spotify with +."))
                .padding(.top, 80)
        } else {
            FindField(prompt: "Find in liked songs", text: $filter).fadesUnderBar().padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 8) {
                if let page { Text("Liked songs").font(.title.bold()).padding(.top, 24).modifier(HiddenFind(proxy: page, hides: true)) }
                Text(liked.lengthSummary).font(.footnote).foregroundStyle(.secondary)
            }
            .onChange(of: liked.count) { _, now in narrowed?.wrappedValue = now < library.library.playable(all).count }
            PlayShuffleButtons(list: liked, name: artist.map { "Liked songs: \($0)" } ?? "Liked songs", source: .likedList(all.count)) {
                Button(picking ? "Done selecting" : "Select songs", systemImage: "checkmark.circle") {
                    picking.toggle()
                    picked = []
                }
                ShareLink(item: LocalLibrary.shareText(name: "Liked songs", items: all)) {
                    Label("Share song list", systemImage: "square.and.arrow.up")
                }
                .optionShare()
                Button("Share as picture", systemImage: "photo") { screens.open(.songCard(.likedList(all.count))) }
                ShareLink(item: CSVFile(name: "Liked songs", content: .songs(all)), preview: SharePreview("Liked songs.csv")) {
                    Label("Export as CSV", systemImage: "tablecells")
                }
                .optionShare()
                let copies = library.duplicateCount(inPlaylist: nil)
                if copies > 0 {
                    Button("Remove \(copies) duplicate\(copies == 1 ? "" : "s")", systemImage: "square.on.square.dashed") {
                        library.removeDuplicates(inPlaylist: nil)
                    }
                }
            }
            SideShelf(spacing: 8, showing: artist) {
                OptionsButton("Sort and filter") {
                    ChoiceRows(all: Order.allCases, picked: $order) { $0.rawValue }
                    Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
                    Toggle("Not played yet", systemImage: "sparkle", isOn: $notPlayedOnly)
                } label: {
                    ActionChip(title: order == .recent ? "Sort" : order.rawValue, icon: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort and filter")
                if downloadedOnly { FilterChip(title: "Downloaded", picked: true, clears: true) { downloadedOnly = false } }
                if notPlayedOnly { FilterChip(title: "Not played yet", picked: true, clears: true) { notPlayedOnly = false } }
                ArtistChipItems(names: library.library.likedArtists(), picked: $artist)
            }
            .padding(.bottom, 8)
            if liked.isEmpty {
                Text("No liked songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
            }
            if picking {
                SongPickBar(picked: liked.filter { picked.contains($0.id) }, name: "Liked songs",
                            removeLabel: "Remove from liked songs", done: { picking = false; picked = [] }, remove: {
                    if picked.count == all.count { picking = false }
                    library.unlike(liked.filter { picked.contains($0.id) })
                    picked = []
                })
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.top, 8)
            }
            ForEach(Array(liked.enumerated()), id: \.element.id) { index, item in
                HStack(spacing: 10) {
                    if picking {
                        Image(systemName: picked.contains(item.id) ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(picked.contains(item.id) ? Color.appAccent : .secondary)
                            .font(.title3)
                            .accessibilityHidden(true)
                    }
                    ItemRow(item: item) {
                        if picking {
                            if picked.remove(item.id) == nil { picked.insert(item.id) }
                        } else {
                            music.play(list: liked, startingAt: index, name: "Liked songs", source: .likedList(all.count))
                        }
                    }
                }
                .accessibilityAddTraits(picking && picked.contains(item.id) ? .isSelected : [])
                .tracksInView(item.id)
            }
        }
    }

    private func sorted(_ all: [MediaItem]) -> [MediaItem] {
        var found = (artist.map { library.library.likedSongs(byArtist: $0, id: nil) } ?? all).matching(filter)
        if downloadedOnly { found = found.filter { player.downloads.contains($0.videoId) } }
        if notPlayedOnly { found = library.library.notPlayedYet(found) }
        switch order {
        case .recent: return found
        case .plays: return library.library.mostPlayedFirst(found)
        case .played: return library.library.recentlyPlayedFirst(found)
        case .title: return found.sortedByTitle()
        case .artist: return found.sortedByArtist()
        }
    }
}

/// Liked songs as a page of its own (from Your Library and Home's Jump back in).
struct LikedSongsPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @State private var scrolled = false
    @State private var narrowed = false

    var body: some View {
        let liked = library.library.playable(library.library.liked)
        let source = MediaItem.likedList(library.library.liked.count)
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) { LikedSongsList(page: proxy, narrowed: $narrowed) }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 24)
            }
            .jumpsToPlaying(narrowed ? nil : liked.first { music.isNow($0) }?.id)
        }
        // Its cover's indigo from the top, as Spotify's list has a colour of its own.
        .topFade(Color(red: 0.24, green: 0.2, blue: 0.56))
        .listTitleBar("Liked songs", after: 110, scrolled: $scrolled, source: PlaySource(name: "Liked songs", list: source),
                      play: liked.isEmpty ? nil : {
            music.play(list: liked, startingAt: 0, name: "Liked songs", source: source)
        })
    }
}
