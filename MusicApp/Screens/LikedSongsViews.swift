import MusicCore
import SwiftUI

/// Liked songs: find, sort, play and shuffle. In Library's Songs and on its own page.
struct LikedSongsList: View {
    enum Order: String, CaseIterable { case recent = "Recently liked", title = "Title", artist = "Artist", plays = "Most played", played = "Recently played" }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @State private var filter = ""
    @State private var order: Order = .recent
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
            Text("Songs you like appear here. Use the heart in the player or Like in any song's menu, or import them from Spotify with +.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        } else {
            HStack(spacing: 8) {
                FindField(prompt: "Find in liked songs", text: $filter)
                Menu {
                    Picker("Sort", selection: $order) {
                        ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
                    Toggle("Not played yet", systemImage: "sparkle", isOn: $notPlayedOnly)
                    Section {
                        Button(picking ? "Done selecting" : "Select songs", systemImage: "checkmark.circle") {
                            picking.toggle()
                            picked = []
                        }
                        ShareLink(item: LocalLibrary.shareText(name: "Liked songs", items: all)) {
                            Label("Share song list", systemImage: "square.and.arrow.up")
                        }
                        ShareLink(item: CSVFile(name: "Liked songs", content: .songs(all)), preview: SharePreview("Liked songs.csv")) {
                            Label("Export as CSV", systemImage: "tablecells")
                        }
                        let copies = library.duplicateCount(inPlaylist: nil)
                        if copies > 0 {
                            Button("Remove \(copies) duplicate\(copies == 1 ? "" : "s")", systemImage: "square.on.square.dashed") {
                                library.removeDuplicates(inPlaylist: nil)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").frame(width: 36, height: 36)
                                .accessibilityLabel("Sort, filter and more")
                }
            }
            .padding(.bottom, 10)
            ArtistChips(names: library.library.likedArtists(), picked: $artist)
                .padding(.bottom, 10)
            PlayShuffleButtons(list: liked, name: artist.map { "Liked songs: \($0)" } ?? "Liked songs", source: .likedList(all.count))
            Text(liked.lengthSummary).font(.footnote).foregroundStyle(.secondary).padding(.top, 6)
            if liked.isEmpty {
                Text("No liked songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
            }
            if picking {
                SongPickBar(picked: liked.filter { picked.contains($0.id) }, name: "Liked songs",
                            removeLabel: "Remove from liked songs") {
                    library.unlike(liked.filter { picked.contains($0.id) })
                    picked = []
                }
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
                    ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                        if picking {
                            if picked.remove(item.id) == nil { picked.insert(item.id) }
                        } else {
                            music.play(list: liked, startingAt: index, name: "Liked songs", source: .likedList(all.count))
                        }
                    }
                }
                .accessibilityAddTraits(picking && picked.contains(item.id) ? .isSelected : [])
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

/// Liked songs as a page of its own (from Home's Jump back in).
struct LikedSongsPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @State private var scrolled = false

    var body: some View {
        let liked = library.library.playable(library.library.liked)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Liked songs").font(.title.bold()).padding(.top, 24).padding(.bottom, 14)
                LikedSongsList()
            }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
        }
        // Its cover's indigo from the top, as Spotify's list has a colour of its own.
        .background(alignment: .top) {
            LinearGradient(colors: [Color(red: 0.24, green: 0.2, blue: 0.56), .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 420)
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)
        }
        .listTitleBar("Liked songs", after: 50, scrolled: $scrolled, play: liked.isEmpty ? nil : {
            music.play(list: liked, startingAt: 0, name: "Liked songs")
        })
    }
}
