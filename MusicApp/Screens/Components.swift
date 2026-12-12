import AVKit
import MusicCore
import SwiftUI

extension Color {
    /// The one accent: teal, picked from the phase 1 mockups.
    static let appAccent = Color(red: 0x14 / 255, green: 0xA3 / 255, blue: 0x8B / 255)
    static let surface = Color(white: 0.11)
    static let surfaceRaised = Color(white: 0.17)
}

/// The tabs, their pushed pages, and the screens shown above them, opened from anywhere.
@MainActor
@Observable
final class AppScreens {
    enum Tab: Hashable { case home, search, library }

    var tab: Tab = .home
    var homePath: [Route] = []
    var searchPath: [Route] = []
    var libraryPath: [Route] = []
    var showPlayer = false
    var showQueue = false
    var showSettings = false
    /// The YouTube Music page itself, in front of the app's screens.
    var showPage = false

    /// Pushes a page on the tab in front, closing the player first when it is open.
    func open(_ route: Route) {
        showQueue = false
        showPlayer = false
        switch tab {
        case .home: homePath.append(route)
        case .search: searchPath.append(route)
        case .library: libraryPath.append(route)
        }
    }

    /// Opens the item's page, or plays it when it has none (songs, radios).
    func openOrPlay(_ item: MediaItem, _ music: MusicService) {
        if let route = Self.route(for: item) { open(route) } else { music.play(item) }
    }

    /// A shelf's See all: an album or playlist page, an artist page, or the shelf in full.
    func openAll(_ shelf: Shelf) {
        if let link = shelf.more, link.isList {
            open(.collection(MediaItem(kind: .playlist, title: shelf.title, browseId: link.browseId)))
        } else if let link = shelf.more, link.isArtist {
            open(.artist(MediaItem(kind: .artist, title: shelf.title, browseId: link.browseId)))
        } else {
            open(.seeAll(shelf))
        }
    }

    /// The page an item opens: albums and playlists their track list, artists their page.
    static func route(for item: MediaItem) -> Route? {
        switch item.kind {
        case .album, .playlist:
            // Radios and mixes ("RD…") without a page of their own just play.
            let listPage = item.playlistId.flatMap { $0.hasPrefix("RD") ? nil : "VL" + $0 }
            guard let browseId = item.browseId ?? listPage else { return nil }
            var target = item
            target.browseId = browseId
            return .collection(target)
        case .artist:
            return item.browseId == nil ? .artistSongs(item.title) : .artist(item)
        default:
            return nil
        }
    }
}

/// Pages pushed inside a tab.
enum Route: Hashable {
    case mood(Mood)
    /// An artist's page from YouTube Music (needs `browseId`).
    case artist(MediaItem)
    /// An artist known only by name: a songs search.
    case artistSongs(String)
    /// An album or playlist page (`browseId`).
    case collection(MediaItem)
    case history
    case localPlaylist(UUID)
    case stats
    case hidden
    case liked
    case downloads
    /// A shelf in full: its "More" page from YouTube Music, or all of its own items.
    case seeAll(Shelf)
    /// A Library folder of phone playlists, by name.
    case folder(String)
    case librarySearch
}

/// Artwork from YouTube Music, or a plain tile while it loads or when there is none. Images
/// come through `ArtworkLoader`, so ones seen before show at once.
struct Artwork: View {
    let url: URL?
    var size: CGFloat
    var corner: CGFloat = 8
    var circle = false

    @Environment(\.displayScale) private var scale
    @State private var image: UIImage?
    @State private var shownURL: URL?

    private var pixels: Int {
        // Rounded up to steps of 64, so nearby sizes share one cached image.
        let wanted = Int((size * scale).rounded(.up))
        return max(64, (wanted + 63) / 64 * 64)
    }

    var body: some View {
        let ready = shownURL == url ? image : url.flatMap { ArtworkLoader.shared.cached($0, pixels: pixels) }
        Group {
            if let ready {
                Image(uiImage: ready).resizable().scaledToFill()
            } else {
                Rectangle().fill(Color.surfaceRaised)
                    .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
            }
        }
        .frame(width: size, height: size)
        .clipShape(circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: corner)))
        // Covers are decoration for VoiceOver; the title beside them says what it is.
        .accessibilityHidden(true)
        .task(id: url) {
            guard let url else {
                image = nil
                shownURL = nil
                return
            }
            if shownURL == url, image != nil { return }
            let loaded = await ArtworkLoader.shared.image(url, pixels: pixels)
            guard !Task.isCancelled else { return }
            image = loaded
            shownURL = url
        }
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.bold())
            Spacer()
            trailing().font(.subheadline)
        }
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// One song or list as a row: artwork, title, subtitle, and the actions menu.
struct ItemRow: View {
    let item: MediaItem
    var isCurrent = false
    var showsDuration = false
    let action: () -> Void
    @Environment(PlayerController.self) private var player

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 48, corner: item.kind == .artist ? 24 : 6, circle: item.kind == .artist)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1).foregroundStyle(isCurrent ? Color.appAccent : .primary)
                        HStack(spacing: 4) {
                            if item.isTrack { DownloadMark(videoId: item.videoId) }
                            Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                ItemActions(item: item)
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 32, height: 40)
            }
            .accessibilityLabel("More for \(item.title)")
        }
        .padding(.vertical, 4)
        // With no stream (offline, offline mode), songs not downloaded cannot play.
        .opacity(unplayable ? 0.4 : 1)
        .accessibilityHint(unplayable ? "Not downloaded; needs a connection" : "")
        .contextMenu { ItemActions(item: item) }
    }

    /// With no stream (offline, offline mode), a song not downloaded cannot play.
    private var unplayable: Bool { item.isTrack && !player.canStream && !player.downloads.contains(item.videoId) }

    private var subtitle: String {
        var text = item.subtitle.isEmpty ? item.artist : item.subtitle
        if showsDuration, let duration = item.duration { text += (text.isEmpty ? "" : " · ") + formatTime(duration) }
        return text
    }
}

/// A square card for an album, playlist, mix or song in a shelf.
struct ItemCard: View {
    let item: MediaItem
    var size: CGFloat = 140
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Artwork(url: item.artwork(size: 400), size: size, corner: item.kind == .artist ? size / 2 : 8, circle: item.kind == .artist)
                Text(item.title).font(.subheadline).lineLimit(1)
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { ItemActions(item: item) }
    }
}

/// The actions every song or list offers, in its menu and on a long press.
struct ItemActions: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    var body: some View {
        // How often it played here (the 90 days of history kept), as the menu's first line.
        if item.isTrack, let line = PlayCount(of: item.videoId, in: library.library.history).line(now: Date()) {
            Section { Text(line) }
        }
        if item.kind != .artist {
            Button("Play", systemImage: "play.fill") { music.play(item) }
        }
        if !item.isTrack, item.kind != .artist {
            Button("Shuffle", systemImage: "shuffle") { music.shufflePlay(item) }
        }
        if item.isTrack, let albumId = item.albumId {
            Button("Go to album", systemImage: "square.stack") {
                screens.open(.collection(MediaItem(kind: .album, title: item.album, artist: item.artist, browseId: albumId)))
            }
        }
        if let artistId = item.artistId, item.kind != .artist {
            Button("Go to artist", systemImage: "person") {
                screens.open(.artist(MediaItem(kind: .artist, title: item.artist, artist: item.artist, browseId: artistId)))
            }
        } else if item.isTrack, !item.artist.isEmpty {
            Button("More by \(item.artist)", systemImage: "person") { screens.open(.artistSongs(item.artist)) }
        }
        if item.isTrack {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.playNext(item) }
            Button("Add to queue", systemImage: "text.append") { music.addToQueue(item) }
            Button("Start radio", systemImage: "dot.radiowaves.left.and.right") { music.startRadio(item) }
            let liked = library.isLiked(item.videoId)
            Button(liked ? "Remove from liked songs" : "Like", systemImage: liked ? "heart.slash" : "heart") {
                library.toggleLike(item)
            }
            Menu("Add to playlist", systemImage: "text.badge.plus") {
                Button("New playlist", systemImage: "plus") {
                    let id = library.createPlaylist(named: item.title)
                    library.add(item, toPlaylist: id)
                }
                // A checkmark marks playlists that have the song; tapping one takes it out.
                ForEach(library.library.orderedPlaylists) { playlist in
                    if library.playlist(playlist.id, contains: item.videoId), let videoId = item.videoId {
                        Button(playlist.name, systemImage: "checkmark") { library.remove(videoId, fromPlaylist: playlist.id) }
                            .accessibilityValue("Added")
                    } else {
                        Button(playlist.name) { library.add(item, toPlaylist: playlist.id) }
                    }
                }
            }
            let hidden = library.isHidden(item.videoId)
            Button(hidden ? "Unhide this song" : "Never play this song", systemImage: hidden ? "eye" : "eye.slash") {
                library.toggleHidden(item)
                // Hiding the song playing skips it at once.
                if !hidden, item.videoId == music.player.state.videoId { music.player.control(.next) }
            }
            if !hidden {
                let snoozed = library.library.isSnoozed(item.videoId)
                Button(snoozed ? "Unsnooze" : "Snooze for 30 days", systemImage: snoozed ? "moon.zzz.fill" : "moon.zzz") {
                    if snoozed { library.unsnooze(item.videoId) } else { library.snooze(item) }
                    if !snoozed, item.videoId == music.player.state.videoId { music.player.control(.next) }
                }
            }
            hideArtistButton
            if let videoId = item.videoId {
                if music.player.downloads.contains(videoId) {
                    Button("Remove download", systemImage: "arrow.down.circle.dotted", role: .destructive) {
                        music.removeDownloads([item])
                    }
                } else if music.player.downloader.isQueued(videoId) {
                    Button("Cancel download", systemImage: "stop.circle") { music.player.downloader.cancel(videoId) }
                } else {
                    Button("Download", systemImage: "arrow.down.circle") { music.download(item) }
                }
            }
        } else if item.kind == .album || item.kind == .playlist {
            ListActions(item: item)
            Button("Download", systemImage: "arrow.down.circle") { music.download(item) }
        } else if item.kind == .artist {
            hideArtistButton
        }
        if !item.isTrack, item.browseId != nil {
            PinButton(item: item)
        }
        if let link = item.shareLink {
            ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }
        }
    }

    /// Don't play this artist (the song's first credited artist, or the artist itself).
    @ViewBuilder
    private var hideArtistButton: some View {
        let name = LocalLibrary.mainArtist(of: item)
        let id = item.kind == .artist ? item.browseId : item.artistId
        if !name.isEmpty {
            let hidden = library.isArtistHidden(name, id: id)
            Button(hidden ? "Play \(name) again" : "Don't play \(name)", systemImage: hidden ? "person" : "person.slash") {
                library.toggleHiddenArtist(name, id: id, thumbnail: item.kind == .artist ? item.thumbnail : nil)
                // Hiding the artist playing skips the song at once.
                if !hidden, let state = music.player.state.item, library.isBlocked(state) { music.player.control(.next) }
            }
        }
    }
}

extension MediaItem {
    /// The YouTube Music address of the song, list or artist, for sharing.
    var shareLink: URL? {
        if isTrack, let videoId { return URL(string: "https://music.youtube.com/watch?v=\(videoId)") }
        if let playlistId, !playlistId.hasPrefix("RD") { return URL(string: "https://music.youtube.com/playlist?list=\(playlistId)") }
        if let browseId { return URL(string: "https://music.youtube.com/browse/\(browseId)") }
        return nil
    }
}

/// A whole album's or playlist's songs: into the queue, into a playlist, or liked.
private struct ListActions: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.queue(item, next: true) }
        Button("Add to queue", systemImage: "text.append") { music.queue(item, next: false) }
        Menu("Add songs to playlist", systemImage: "text.badge.plus") {
            Button("New playlist", systemImage: "plus") { music.addSongs(of: item, toPlaylist: nil) }
            ForEach(library.library.orderedPlaylists.filter { LocalLibrary.phoneListId($0.id) != item.browseId }) { playlist in
                Button(playlist.name) { music.addSongs(of: item, toPlaylist: playlist.id) }
            }
        }
        if item.browseId != LocalLibrary.likedListId {
            Button("Like all songs", systemImage: "heart") { music.likeSongs(of: item) }
        }
    }
}

/// The system output picker (AirPlay, Bluetooth, speaker).
struct OutputPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .secondaryLabel
        picker.activeTintColor = UIColor(Color.appAccent)
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// Shown when a page from YouTube Music could not load.
struct LoadProblem: View {
    let message: String
    let retry: () -> Void
    @Environment(PlayerController.self) private var player

    var body: some View {
        VStack(spacing: 10) {
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try again") {
                // Requests go through the page, so a page that failed to load comes back first.
                if player.loadError != nil { player.reload() }
                retry()
            }
            .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

extension View {
    /// Swipe right on a song in a list: Play next (full swipe) or Add to queue.
    func queueSwipes(_ item: MediaItem, _ music: MusicService) -> some View {
        swipeActions(edge: .leading, allowsFullSwipe: true) {
            if item.isTrack {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.playNext(item) }
                    .tint(Color.appAccent)
                Button("Add to queue", systemImage: "text.append") { music.addToQueue(item) }
                    .tint(.gray)
            }
        }
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let rest = total % 60
    return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
}

/// Retries a page request a few times while YouTube Music is still starting.
@MainActor
func loadWithRetry<Value>(_ attempts: Int = 4, _ work: () async throws -> Value) async throws -> Value {
    var lastError: Error?
    for attempt in 0..<attempts {
        do {
            return try await work()
        } catch {
            lastError = error
            if attempt < attempts - 1 { try? await Task.sleep(for: .seconds(2)) }
        }
    }
    throw lastError ?? PlayerController.PageError.noAnswer
}
