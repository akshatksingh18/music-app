import MusicCore
import SwiftUI

/// The song playing, full screen in its cover's colour (Spotify's): playback, saving and quick
/// controls, with the lyrics, artist and related cards under them.
struct PlayerView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    @State private var scrubbing: Double?
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24
    @AppStorage(PlaybackSpeed.pitchKey) private var pitchFollows = false
    @State private var carMode = false
    @State private var options: MediaItem?
    /// Bumped by a like from a double tap, for the haptic and the heart that flashes.
    @State private var likeTaps = 0
    @State private var heartFlash = false
    /// How far the artwork is pulled sideways (in screen widths), and the songs changed by it (for the haptic).
    @State private var artworkPull: CGFloat = 0
    /// The song whose cover was swiped in: it stays there until its own artwork is the player's.
    @State private var arrived: MediaItem?
    @State private var slideBack: Task<Void, Never>?
    @State private var swipes = 0
    /// Scrolled down to the cards: the song and Play stay at the top.
    @State private var atCards = false

    /// How far down the finger has pulled the player; let go far or fast enough, it closes.
    @State private var pull: CGFloat = 0

    private func close() { screens.showPlayer = false }

    private var nowPlaying: MediaItem? { music.nowPlayingItem }

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        ScrollView {
            LazyVStack(spacing: 0) {
                page(state)
                    // The first card peeks in under the buttons.
                    .containerRelativeFrame(.vertical) { height, _ in max(640, height - 52) }
                PlayerCards(item: nowPlaying ?? music.resumeSong)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 520 } action: { _, now in
            withAnimation(.easeOut(duration: 0.2)) { atCards = now }
        }
        .background { PlayerBackdrop() }
        .accessibilityAction(.escape) { close() }
        .overlay(alignment: .top) {
            if atCards, let item = nowPlaying ?? music.resumeSong { PlayerSlimBar(item: item).transition(.opacity) }
        }
        // The app's notices (Undo a skip, a like) sit under this page; at the top, clear of the controls.
        .overlay(alignment: .top) { UndoToast().padding(.top, 52) }
        // From the page's top a drag down moves the whole player with the finger (Spotify's).
        .visualEffect { [pull = pull] page, frame in
            page.offset(y: (frame.size.height + frame.safeAreaInsets.top + frame.safeAreaInsets.bottom) * pull)
        }
        .gesture(DirectedPan(way: .down, allowed: { scrubbing == nil }) { state, moved, speed in
            switch state {
            case .began, .changed: pull = max(moved, 0)
            case .ended where moved > 0.15 && speed > -0.3 || speed > 0.7: close()
            default: withAnimation(.snappy(duration: 0.25)) { pull = 0 }
            }
        })
        // Opened again while it was still sliding away.
        .onChange(of: screens.showPlayer) { _, shown in if shown { pull = 0 } }
        .onAppear { screens.presentPendingQueue() }
        .sheet(item: $options) { item in
            SongOptions(item: item) { playerOptions(item) }
        }
        .sheet(isPresented: $screens.showQueue) { QueueView().songSheets() }
        .sheet(isPresented: $screens.showRelated, onDismiss: screens.presentPendingQueue) {
            RelatedView(item: nowPlaying).songSheets()
        }
        // A clear cover keeps what is behind it in the window, where the web page has to stay to play.
        .fullScreenCover(isPresented: $carMode) { CarModeView().presentationBackground(.clear) }
        .sensoryFeedback(.impact(weight: .light), trigger: likeTaps)
        .sensoryFeedback(.selection, trigger: swipes)
    }

    /// The player itself, filling the screen; the cards are below it.
    private func page(_ state: PlaybackState) -> some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            artwork(state)
            Spacer(minLength: 10)
            titleRow(state)
            scrubber(state)
            controls(state)
            bottomRow
            statusLine
            RepeatPartChip()
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private var header: some View {
        HStack {
            Button("Close", systemImage: "chevron.down") { close() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
                .buttonStyle(.tap)
            Spacer()
            let from = Text(music.fromName ?? (music.resumeSong == nil ? "YouTube Music" : "Where you left off"))
                .font(.footnote.bold())
            if let page = fromPage {
                Button { screens.open(page) } label: { from.lineLimit(1).frame(minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.tap)
                    .accessibilityHint("Opens the list playing")
            } else {
                from.lineLimit(1)
            }
            Spacer()
            if let item = nowPlaying ?? music.resumeSong {
                Button { options = item } label: { moreIcon }.accessibilityLabel("More")
            } else {
                OptionsButton("Player") { playerOptions(nil) } label: { moreIcon }.accessibilityLabel("More")
            }
        }
        .padding(.horizontal, -12)
        .padding(.top, 2)
    }

    /// The page of the list playing, behind its name.
    private var fromPage: Route? {
        if let list = music.playingList { return AppScreens.route(for: list) }
        if music.upNext.usesSavedFiles { return .downloads }
        return library.library.smartPlaylists.first { $0.name == music.fromName }.map { .smartPlaylist($0.id) }
    }

    private var moreIcon: some View {
        Image(systemName: "ellipsis").font(.title3).foregroundStyle(.white).frame(width: 44, height: 44).contentShape(Rectangle())
    }

    @ViewBuilder private func playerOptions(_ item: MediaItem?) -> some View {
        if let item, let id = item.videoId, id == player.state.videoId {
            let position = player.state.position
            Button("Bookmark \(formatTime(position))", systemImage: "bookmark") {
                library.addBookmark(item, at: position)
            }
            if let link = item.shareLink(at: position) {
                ShareLink(item: link) { Label("Share from \(formatTime(position))", systemImage: "square.and.arrow.up") }.optionShare()
            }
        }
        RepeatPartOption()
        OptionMenu("Sleep timer", systemImage: "moon.zzz") { SleepOptions() }
        OptionMenu("Speed: \(PlaybackSpeed.label(player.speed))", systemImage: "gauge.with.dots.needle.67percent") {
            ChoiceRows(all: PlaybackSpeed.choices, picked: Binding(get: { player.speed }, set: { player.setSpeed($0) })) {
                PlaybackSpeed.label($0)
            }
            Toggle("Only for this song", systemImage: "music.note",
                   isOn: Binding(get: { player.hasOwnSpeed }, set: { player.setOwnSpeed($0) }))
                .disabled(player.state.videoId == nil)
            Toggle("Pitch follows speed", systemImage: "waveform.path",
                   isOn: Binding(get: { pitchFollows }, set: { player.setPitchFollows($0) }))
        }
        Button("Car mode", systemImage: "car") { carMode = true }
        Button(music.isPrivate ? "End private session" : "Private session", systemImage: music.isPrivate ? "eye" : "eye.slash") {
            music.setPrivate(!music.isPrivate)
        }
        Button("Show the YouTube Music page", systemImage: "safari") {
            close()
            screens.showPage = true
        }
    }

    private func artwork(_ state: PlaybackState) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Artwork(url: cover(state), size: side, corner: 8)
                // The covers before and after wait one screen away (the page's margins between them).
                .overlay {
                    let beside = music.neighbours
                    let step = geometry.size.width + 48
                    if let item = beside.previous { Artwork(url: item.artwork(size: 600), size: side, corner: 8).offset(x: -step) }
                    if let item = beside.next { Artwork(url: item.artwork(size: 600), size: side, corner: 8).offset(x: step) }
                }
                .shadow(color: .black.opacity(0.45), radius: 22, y: 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { HeartFlash(on: heartFlash) }
        }
        .aspectRatio(1, contentMode: .fit)
        .contentShape(Rectangle())
        .visualEffect { [pull = artworkPull] cover, frame in cover.offset(x: (frame.size.width + 48) * pull) }
        .onChange(of: state.videoId) { _, _ in
            slideBack?.cancel()
            artworkPull = 0
        }
        .onTapGesture(count: 2) { likeFromArtwork() }
        .gesture(artworkSwipe)
        .accessibilityElement()
        .accessibilityLabel("Artwork")
        .accessibilityAction(named: "Like") { likeFromArtwork() }
        .accessibilityAction(named: "Next") { music.skipToNext() }
        .accessibilityAction(named: "Previous") { music.skipToPrevious() }
    }

    private func cover(_ state: PlaybackState) -> URL? {
        if let song = music.resumeSong { return music.resumeCover(of: song) }
        if let arrived, arrived.videoId == state.videoId, let url = arrived.artwork(size: 600) { return url }
        return state.artworkURL
    }

    /// Swipe the artwork left for the next song, right for the previous one, their covers sliding
    /// in beside it (as Spotify); with none known it only gives a little. A
    /// short or slanted swipe does nothing. It starts only sideways: a gesture that took any drag
    /// kept fast flicks from the page's own scrolling and pull-down.
    private var artworkSwipe: DirectedPan {
        DirectedPan(way: .sideways) { state, moved, _ in
            switch state {
            case .began, .changed:
                slideBack?.cancel()
                artworkPull = moved * (beside(moved) == nil ? 0.5 : 1)
            default:
                let changes = state == .ended && !player.state.adShowing && player.state.videoId != nil && abs(moved) > 0.2
                let incoming = changes ? beside(moved) : nil
                withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) {
                    artworkPull = incoming == nil ? 0 : moved < 0 ? -1 : 1
                }
                guard changes else { return }
                if incoming != nil {
                    arrived = incoming
                    // The song's own change puts the cover in place; without one it slides back.
                    slideBack = Task {
                        try? await Task.sleep(for: .seconds(4))
                        guard !Task.isCancelled else { return }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.9)) { artworkPull = 0 }
                    }
                }
                if moved < 0 { music.skipToNext() } else { music.swipeToPrevious() }
                swipes += 1
            }
        }
    }

    private func beside(_ moved: CGFloat) -> MediaItem? {
        moved < 0 ? music.neighbours.next : music.neighbours.previous
    }

    /// A double tap on the artwork likes the song (never unlikes it) and flashes a heart.
    private func likeFromArtwork() {
        guard let item = nowPlaying else { return }
        if !library.isLiked(item.videoId) { library.saveToLikes(item) }
        likeTaps += 1
        withAnimation(.easeOut(duration: 0.15)) { heartFlash = true }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.easeIn(duration: 0.25)) { heartFlash = false }
        }
    }

    private func titleRow(_ state: PlaybackState) -> some View {
        let item = nowPlaying
        let title = music.shownTitle
        let artist = music.shownArtist
        return HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                if let item, let albumID = item.albumId, !albumID.isEmpty, player.canStream {
                    Button {
                        screens.open(.collection(MediaItem(kind: .album, title: item.album, artist: item.artist, browseId: albumID)))
                    } label: {
                        Text(title).font(.system(size: titleSize, weight: .bold)).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 32, alignment: .bottomLeading).contentShape(Rectangle())
                    }
                    .accessibilityHint(item.album.isEmpty ? "Open album" : "Open album \(item.album)")
                } else {
                    Text(title).font(.system(size: titleSize, weight: .bold)).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let item, !artist.isEmpty, player.canStream {
                    Button {
                        let name = item.artist.isEmpty ? artist : item.artist
                        screens.openOrPlay(MediaItem(kind: .artist, title: name, artist: name, browseId: item.artistId), music)
                    } label: {
                        Text(artist).fontWeight(.medium).lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 32, alignment: .topLeading).contentShape(Rectangle())
                        .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .accessibilityHint(item.artistId == nil ? "More by this artist" : "Open artist")
                } else {
                    Text(artist).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
                }
            }
            .buttonStyle(.tap)
            if let song = item ?? music.resumeSong { SavePlayingSong(item: song, font: .title) }
        }
    }

    private func scrubber(_ state: PlaybackState) -> some View {
        // Redrawn every frame while playing (up to 30 a second), so the bar glides as the lock
        // screen's does instead of stepping.
        // With nothing playing, the place the last song was left at.
        let left = music.resumePoint
        let duration = left?.item.duration ?? state.duration
        return TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !music.isPlaying)) { context in
            let length = max(duration, 1)
            let shown = scrubbing ?? min(left?.position ?? player.position(at: context.date), length)
            VStack(spacing: 0) {
                PlayerScrubber(position: shown, length: length, enabled: left == nil && state.duration > 0 && !state.adShowing,
                               part: player.part.map { $0.start...max($0.end ?? shown, $0.start) }, scrubbing: $scrubbing) { player.control(.seek($0)) }
                HStack {
                    Text(formatTime(shown))
                    Spacer()
                    // Long mixes and talks: jump back 15 s or on 30 s.
                    if state.duration >= LongPlaces.minimumLength, !state.adShowing {
                        HStack(spacing: 28) {
                            Button("Back 15 seconds", systemImage: "gobackward.15") {
                                player.control(.seek(max(player.position(at: Date()) - 15, 0)))
                            }
                            Button("Forward 30 seconds", systemImage: "goforward.30") {
                                player.control(.seek(min(player.position(at: Date()) + 30, state.duration - 1)))
                            }
                        }
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .buttonStyle(.tap)
                        Spacer()
                    }
                    Text("-" + formatTime(max(duration - shown, 0)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.65))
            }
        }
        .padding(.top, 10)
    }

    private func controls(_ state: PlaybackState) -> some View {
        let length = music.resumePoint == nil && state.duration > 0 && !state.adShowing ? state.duration : nil
        return HStack {
            Button("Shuffle", systemImage: "shuffle") { music.toggleShuffle() }
                .font(.title2.weight(.medium))
                .frame(width: 44, height: 44)
                .foregroundStyle(music.upNext.isShuffled ? Color.appAccent : Color.primary)
                .accessibilityValue(music.upNext.isShuffled ? "On" : "Off")
            Spacer()
            HoldToWindButton(title: "Previous", icon: "backward.end.fill", forward: false, length: length, place: $scrubbing) { music.skipToPrevious() }
                .font(.title)
            Spacer()
            PlayingButton()
            Spacer()
            HoldToWindButton(title: "Next", icon: "forward.end.fill", forward: true, length: length, place: $scrubbing) { music.skipToNext() }
                .font(.title)
            Spacer()
            OptionsButton("Sleep timer") { SleepOptions() } label: {
                Image(systemName: music.sleepTimer == nil ? "moon.zzz" : "moon.zzz.fill")
                    .font(.title2)
                    .foregroundStyle(music.sleepTimer == nil ? Color.primary : Color.appAccent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(music.sleepTimer == nil ? "Off" : "On")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.tap)
        .padding(.horizontal, -10)
        .padding(.vertical, 6)
    }

    private var bottomRow: some View {
        HStack(spacing: 0) {
            OutputPicker().frame(width: 44, height: 44)
            Spacer(minLength: 0)
            if let link = (nowPlaying ?? music.resumeSong)?.shareLink {
                ShareLink(item: link) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                    .accessibilityLabel("Share")
            }
            Button { screens.showQueue = true } label: {
                Image(systemName: "list.bullet").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Open queue")
        }
        .padding(.horizontal, -12)
        .buttonStyle(.tap)
        .font(.title3)
    }

    /// Shown only while a sleep timer or a private session is on.
    @ViewBuilder
    private var statusLine: some View {
        let text = statusText
        if !text.isEmpty {
            Label(text, systemImage: music.sleepTimer == nil ? "eye.slash" : "moon.zzz.fill")
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.12), in: Capsule())
                .padding(.top, 10)
        }
    }

    private var statusText: String {
        var parts: [String] = []
        switch music.sleepTimer {
        case .at(let date): parts.append("Sleep at " + date.formatted(date: .omitted, time: .shortened))
        case .songs:
            let left = music.sleepSongsLeft ?? 1
            parts.append(left <= 1 ? "Sleep after this song" : "Sleep after \(left) songs")
        case .endOfList: parts.append("Sleep at the end of the list")
        case nil: break
        }
        let privateList = nowPlaying.map { music.playsPrivately($0) } ?? false
        if music.isPrivate {
            parts.append("Private session")
        } else if privateList {
            parts.append("Plays kept private")
        }
        return parts.joined(separator: " · ")
    }
}

/// The heart that flashes over the artwork when a double tap likes the song.
private struct HeartFlash: View {
    let on: Bool

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: 90))
            .foregroundStyle(Color.appAccent)
            .opacity(on ? 0.9 : 0)
            .scaleEffect(on ? 1 : 0.6)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
