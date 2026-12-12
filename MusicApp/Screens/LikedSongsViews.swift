import MusicCore
import SwiftUI

/// Liked songs: find, sort, play and shuffle. In Library's Songs and on its own page.
struct LikedSongsList: View {
    enum Order: String, CaseIterable { case recent = "Recently liked", title = "Title", artist = "Artist", plays = "Most played" }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @State private var filter = ""
    @State private var order: Order = .recent
    @State private var downloadedOnly = false
    @State private var notPlayedOnly = false
    /// An artist chip picked: only their liked songs show.
    @State private var artist: String?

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
            ForEach(Array(liked.enumerated()), id: \.element.id) { index, item in
                ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                    music.play(list: liked, startingAt: index, name: "Liked songs", source: .likedList(all.count))
                }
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
        let query = filter.trimmingCharacters(in: .whitespaces)
        let base = artist.map { library.library.likedSongs(byArtist: $0, id: nil) } ?? all
        var found = query.isEmpty ? base : base.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
        if downloadedOnly { found = found.filter { player.downloads.contains($0.videoId) } }
        if notPlayedOnly { found = library.library.notPlayedYet(found) }
        switch order {
        case .recent: return found
        case .plays: return library.library.mostPlayedFirst(found)
        case .title: return found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return found.sorted {
                let byArtist = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                return byArtist == .orderedSame ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending : byArtist == .orderedAscending
            }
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
