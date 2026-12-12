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
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Find in liked songs", text: $filter).autocorrectionDisabled()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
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
            artistChips
            PlayShuffleButtons(list: liked, name: artist.map { "Liked songs: \($0)" } ?? "Liked songs", source: .likedList(all.count))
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

    /// The artists with three or more liked songs; tapping one shows only theirs (again: all).
    @ViewBuilder
    private var artistChips: some View {
        let names = library.library.likedArtists()
        if names.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(names, id: \.self) { name in
                        Button(name) { artist = artist == name ? nil : name }
                            .font(.subheadline)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(artist == name ? Color.appAccent : Color.surfaceRaised, in: Capsule())
                            .foregroundStyle(artist == name ? Color.white : Color.primary)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(artist == name ? .isSelected : [])
                    }
                }
            }
            .padding(.bottom, 10)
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
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) { LikedSongsList() }
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
        }
        .navigationTitle("Liked songs")
    }
}
