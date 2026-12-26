import AVKit
import MusicCore
import SwiftUI

extension Color {
    /// The one accent: teal, picked from the phase 1 mockups.
    static let appAccent = Color(red: 0x36 / 255, green: 0xD3 / 255, blue: 0xB0 / 255)
    /// Tiles and cards on the soft black page (`appPage`): Spotify's #2a2a2a.
    static let surface = Color(white: 0.165)
    /// The queue's and the song menu's sheets.
    static let sheet = Color(white: 0.106)
    static let surfaceRaised = Color(white: 0.22)
}

/// The tabs, their pushed pages, and the screens shown above them, opened from anywhere.
@MainActor
@Observable
final class AppScreens {
    enum Tab: Hashable { case home, search, library }
    /// What Create makes: the question or sheet open for it.
    enum Making: Hashable { case playlist, smartPlaylist, radio, importing }

    var tab: Tab = .home
    var homePath: [Route] = []
    var searchPath: [Route] = []
    var libraryPath: [Route] = []
    /// How much of the screen's end the player and tabs cover (`ListeningDock` measures itself).
    var dockHeight: CGFloat = 112
    var showPlayer = false
    /// The Create button's card over the tabs (`CreateCard`).
    var showCreate = false
    /// The side drawer over the tabs (`SideDrawer`).
    var showDrawer = false
    /// How much of the drawer is still off the screen while a swipe pulls it out: 1 all, 0 none.
    var drawerPull: CGFloat = 0
    var making: Making?
    var showQueue = false
    var pendingQueue = false
    var showDockQueue = false
    var playerAfterQueue = false

    func openQueue() {
        if !showPlayer {
            showDockQueue = true
        } else if showRelated {
            pendingQueue = true
            showRelated = false
        } else {
            showQueue = true
        }
    }

    func dockQueueClosed() {
        guard playerAfterQueue else { return }
        playerAfterQueue = false
        showPlayer = true
    }

    func presentPendingQueue() {
        guard pendingQueue else { return }
        pendingQueue = false
        showQueue = true
    }
    /// The player's Related sheet.
    var showRelated = false
    /// The YouTube Music page itself, in front of the app's screens.
    var showPage = false
    /// How often each tab was tapped while already in front (`select`); its main page watches it.
    private(set) var retaps: [Tab: Int] = [:]

    /// A tap on a tab bar button. Tapping the tab in front closes its pushed pages and takes its
    /// main page back to the start (the top, Home's and Library's first view, an empty search).
    func select(_ picked: Tab) {
        showCreate = false
        showDrawer = false
        guard picked == tab else {
            tab = picked
            return
        }
        switch picked {
        case .home: homePath = []
        case .search: searchPath = []
        case .library: libraryPath = []
        }
        retaps[picked, default: 0] += 1
    }

    /// Pushes a page on the tab in front, unless it is the one showing, closing the player first
    /// when it is open.
    func open(_ route: Route) {
        showDockQueue = false
        playerAfterQueue = false
        pendingQueue = false
        showQueue = false
        showRelated = false
        showPlayer = false
        switch tab {
        case .home: if homePath.last?.samePage(as: route) != true { homePath.append(route) }
        case .search: if searchPath.last?.samePage(as: route) != true { searchPath.append(route) }
        case .library: if libraryPath.last?.samePage(as: route) != true { libraryPath.append(route) }
        }
    }

    /// Settings, or the settings matching `query`.
    func openSettings(_ query: String = "") { open(.settings(query)) }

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
        if item.browseId == LocalLibrary.likedListId { return .liked }
        if let id = item.phonePlaylistId { return .localPlaylist(id) }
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

extension View {
    /// On a tab's main scroll view: when the tab is tapped again, `reset` runs and the page
    /// scrolls to the top.
    func resetsOnRetap(_ tab: AppScreens.Tab, reset: @escaping () -> Void = {}) -> some View {
        modifier(RetapReset(tab: tab, reset: reset))
    }
}

private struct RetapReset: ViewModifier {
    @Environment(AppScreens.self) private var screens
    let tab: AppScreens.Tab
    let reset: () -> Void
    @State private var position = ScrollPosition(edge: .top)

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: screens.retaps[tab, default: 0]) {
                reset()
                withAnimation { position.scrollTo(edge: .top) }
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
    case whatsNew
    case localPlaylist(UUID)
    case smartPlaylist(UUID)
    case bookmarks
    case later
    case qrCode(MediaItem)
    case songCard(MediaItem)
    case playlistInsights(UUID)
    case stats
    case hidden
    case recentlyDeleted
    case liked
    case downloads
    case offlineGroup(OfflineGroup)
    /// A shelf in full: its "More" page from YouTube Music, or all of its own items.
    case seeAll(Shelf)
    /// A Library folder of phone playlists, by name.
    case folder(String)
    case librarySearch
    case madeForYou
    /// Settings, searched for the text when there is some.
    case settings(String)

    /// The same page, though its item came from elsewhere (the player, a card) with other details.
    func samePage(as other: Route) -> Bool {
        switch (self, other) {
        case (.artist(let one), .artist(let two)), (.collection(let one), .collection(let two)):
            one.browseId == two.browseId
        default: self == other
        }
    }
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
        .contentShape(Rectangle())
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
            trailing().font(.footnote.bold()).foregroundStyle(.secondary)
        }
        .padding(.top, 32)
        .padding(.bottom, 12)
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
    /// Off for a song waiting in the queue; nil: teal when it is the song or list playing.
    var isCurrent: Bool?
    var showsDuration = false
    /// A note shown under the song (a phone playlist's Playlist Notes).
    var note: String?
    /// Off where holding the row does something else (drags it in the queue, a bookmark's own
    /// menu); ⋯ has the same.
    var holdOpensMenu = true
    /// Off where the row ends in something else (the cross in recent searches).
    var showsMore = true
    /// Says what each row is ("Song • …"), in a list of mixed kinds.
    var namesKind = false
    /// Ends in the plus or tick that saves the song.
    var savesSong = false
    let action: () -> Void
    @Environment(PlayerController.self) private var player

    var body: some View {
        if holdOpensMenu { row.holdOptions(item) } else { row }
    }

    private var row: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 48, corner: item.kind == .artist ? 24 : 4, circle: item.kind == .artist)
                    VStack(alignment: .leading, spacing: 2) {
                        PlayingTitle(item, isCurrent: isCurrent).lineLimit(1)
                        HStack(spacing: 4) {
                            if item.isTrack { DownloadMark(videoId: item.videoId) } else { ListDownloadMark(listId: item.browseId) }
                            if item.isExplicit == true { ExplicitMark() }
                            Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if let note {
                            Text(note).font(.caption).foregroundStyle(Color.appAccent).lineLimit(2)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.tap)
            .disabled(unplayable)
            if showsMore { SongMoreButton(item: item) }
            if savesSong { SavePlayingSong(item: item, font: .title3).padding(.leading, -12) }
        }
        .padding(.vertical, 8)
        // With no stream (offline, offline mode), songs not downloaded cannot play.
        .opacity(unplayable ? 0.4 : 1)
        .accessibilityHint(unplayable ? "Not downloaded; needs a connection" : "")
    }

    /// With no stream (offline, offline mode), a song not downloaded cannot play.
    private var unplayable: Bool { item.isTrack && !player.canStream && !player.downloads.contains(item.videoId) }

    private var subtitle: String {
        var text = item.subtitle.isEmpty ? item.artist : item.subtitle
        if text.isEmpty, item.kind == .artist { text = "Artist" }
        if namesKind, item.kind != .unknown {
            let kind = item.kind.rawValue.capitalized
            let detail = item.artist.isEmpty ? text : item.artist
            text = detail.isEmpty || detail.hasPrefix(kind) ? (detail.isEmpty ? kind : detail) : "\(kind) • \(detail)"
        }
        if showsDuration, let duration = item.duration { text += (text.isEmpty ? "" : " · ") + formatTime(duration) }
        return text
    }
}

/// A square card for an album, playlist, mix or song in a shelf.
struct ItemCard: View {
    let item: MediaItem
    var size: CGFloat = 143
    /// Off for the title alone (Recents).
    var showsSubtitle = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Artwork(url: item.artwork(size: 400), size: size, corner: item.kind == .artist ? size / 2 : 4, circle: item.kind == .artist)
                PlayingTitle(item).font(.footnote.bold()).lineLimit(1).padding(.top, 2)
                if showsSubtitle, !item.subtitle.isEmpty {
                    Text(item.subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(2).multilineTextAlignment(.leading)
                }
            }
            .frame(width: size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .holdOptions(item)
    }
}

/// The system output picker (AirPlay, Bluetooth, speaker).
struct OutputPicker: UIViewRepresentable {
    var tint = UIColor.secondaryLabel

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = tint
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
    /// The tap shows for a moment, even when the same problem comes straight back.
    @State private var trying = false

    var body: some View {
        VStack(spacing: 10) {
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try again") {
                // Requests go through the page, so a page that failed to load comes back first.
                if player.loadError != nil { player.reload() }
                retry()
                trying = true
            }
            .buttonStyle(.bordered)
            .opacity(trying ? 0 : 1)
            .overlay { if trying { ProgressView() } }
            .task(id: trying) {
                guard trying else { return }
                try? await Task.sleep(for: .seconds(1.5))
                trying = false
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

extension View {
    /// Play next and Add to queue on a right swipe, and Note when `note` is given (phone playlists).
    func queueSwipes(_ item: MediaItem, _ music: MusicService, note: (() -> Void)? = nil) -> some View {
        swipeActions(edge: .leading, allowsFullSwipe: true) {
            if item.isTrack {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.playNext(item) }
                    .tint(Color.appAccent)
                Button("Add to queue", systemImage: "text.append") { music.addToQueue(item) }
                    .tint(.gray)
                if let note {
                    Button("Note", systemImage: "note.text") { note() }.tint(.indigo)
                }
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

/// Share receipt (Stats, a month, Your year): a listening receipt as text, shown only when
/// something was played.
struct ReceiptShareLink: View {
    let period: String
    let lines: [ListeningReceipt.Line]
    let plays: Int
    let minutes: Int

    var body: some View {
        if let receipt = ListeningReceipt.text(period: period, lines: lines, plays: plays, minutes: minutes) {
            ShareLink(item: receipt) { Label("Share receipt", systemImage: "list.bullet.rectangle") }
        }
    }
}
