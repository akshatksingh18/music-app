import MusicCore
import SwiftUI

/// Playback, saving and quick controls above the lyrics, queue and artist cards.
struct PlayerView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss

    @State private var scrubbing: Double?
    /// Lyrics stay open across songs and player openings.
    @AppStorage("playerLyrics") private var showLyrics = false
    @AppStorage(PlaybackSpeed.pitchKey) private var pitchFollows = false
    @State private var carMode = false
    @State private var options: MediaItem?
    @State private var pendingCar = false
    @State private var pendingPage = false
    /// Bumped by a like from a double tap, for the haptic and the heart that flashes.
    @State private var likeTaps = 0
    @State private var heartFlash = false
    /// How far the artwork is pulled sideways, and the songs changed by it (for the haptic).
    @GestureState private var artworkPull: CGFloat = 0
    @State private var swipes = 0
    /// Scrolled down to the cards: the song and Play stay at the top.
    @State private var atCards = false

    private var nowPlaying: MediaItem? { music.nowPlayingItem }

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        ScrollView {
            LazyVStack(spacing: 0) {
                page(state)
                    .containerRelativeFrame(.vertical) { height, _ in max(705, height) }
                PlayerCards(item: nowPlaying, lyricsShown: showLyrics)
                    .padding(.bottom, 32)
            }
        }
        .scrollIndicators(.hidden)
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 520 } action: { _, now in
            withAnimation(.easeOut(duration: 0.2)) { atCards = now }
        }
        .background { PlayerBackdrop() }
        .overlay(alignment: .top) {
            if atCards, let item = nowPlaying { PlayerSlimBar(item: item).transition(.opacity) }
        }
        // The app's notices (Undo a skip, a like) sit under this sheet; at the top, clear of the controls.
        .overlay(alignment: .top) { UndoToast().padding(.top, 52) }
        .onAppear { screens.presentPendingQueue() }
        .sheet(item: $options, onDismiss: finishOptions) { item in
            SongOptions(item: item) { Section { playerOptions(item) } }
        }
        .sheet(isPresented: $screens.showQueue) { QueueView().songSheets() }
        .sheet(isPresented: $screens.showRelated, onDismiss: screens.presentPendingQueue) {
            RelatedView(item: nowPlaying).songSheets()
        }
        .fullScreenCover(isPresented: $carMode) { CarModeView() }
        .sensoryFeedback(.impact(weight: .light), trigger: likeTaps)
        .sensoryFeedback(.selection, trigger: swipes)
    }

    /// The player itself, filling the screen; the cards are below it.
    private func page(_ state: PlaybackState) -> some View {
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            if showLyrics {
                LyricsPanel(item: nowPlaying)
            } else {
                artwork(state)
            }
            Spacer(minLength: 10)
            titleRow(state)
            scrubber(state)
            controls(state)
            bottomRow
            nextUp
            Button("Related music") { screens.showRelated = true }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
                .disabled(state.videoId == nil).frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 14)
            statusLine
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    /// The app's next song (queued or the phone list's), when it knows it, and the two after it
    /// (Qobuz's queue peek); opens the queue.
    @ViewBuilder
    private var nextUp: some View {
        let upcoming = music.upcoming(3)
        if let next = upcoming.first {
            let then = upcoming.dropFirst().map(\.title).joined(separator: ", ")
            Button { screens.showQueue = true } label: {
                VStack(spacing: 1) {
                    HStack(spacing: 6) {
                        Text("Next").font(.caption.bold()).foregroundStyle(Color.appAccent)
                        Text(next.artist.isEmpty ? next.title : "\(next.title) · \(next.artist)")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if !then.isEmpty {
                        Text("Then \(then)").font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.tap)
            .padding(.top, 2)
            .accessibilityLabel("Next: \(next.title)\(next.artist.isEmpty ? "" : " by \(next.artist)")\(then.isEmpty ? "" : ", then \(then)")")
            .accessibilityHint("Opens the queue")
        }
    }

    private var header: some View {
        HStack {
            Button("Close", systemImage: "chevron.down") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
                .buttonStyle(.tap)
            Spacer()
            VStack(spacing: 2) {
                Text(music.resumeSong == nil ? "PLAYING FROM" : "WHERE YOU LEFT OFF").font(.caption2).foregroundStyle(.secondary)
                Text(music.resumeSong == nil ? music.playingFrom ?? "YouTube Music" : "Play carries on").font(.footnote.bold()).lineLimit(1)
            }
            Spacer()
            if let item = nowPlaying ?? music.resumeSong {
                Button { options = item } label: { moreIcon }.accessibilityLabel("More")
            } else {
                Menu { playerOptions(nil) } label: { moreIcon }.accessibilityLabel("More")
            }
        }
        .padding(.top, 8)
    }

    private var moreIcon: some View {
        Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
    }

    private func finishOptions() {
        if pendingCar { pendingCar = false; carMode = true }
        if pendingPage { pendingPage = false; dismiss(); screens.showPage = true }
    }

    @ViewBuilder private func playerOptions(_ item: MediaItem?) -> some View {
        if let item, let id = item.videoId, id == player.state.videoId {
            let position = player.state.position
            Button("Bookmark \(formatTime(position))", systemImage: "bookmark") {
                library.addBookmark(item, at: position)
                options = nil
            }
            if let link = item.shareLink(at: position) {
                ShareLink(item: link) { Label("Share from \(formatTime(position))", systemImage: "square.and.arrow.up") }
            }
        }
        OptionMenu("Sleep timer", systemImage: "moon.zzz") { SleepOptions() }
        OptionMenu("Speed: \(PlaybackSpeed.label(player.speed))", systemImage: "gauge.with.dots.needle.67percent") {
            Picker("Speed", selection: Binding(get: { player.speed }, set: { player.setSpeed($0) })) {
                ForEach(PlaybackSpeed.choices, id: \.self) { Text(PlaybackSpeed.label($0)).tag($0) }
            }
            Toggle("Only for this song", systemImage: "music.note",
                   isOn: Binding(get: { player.hasOwnSpeed }, set: { player.setOwnSpeed($0) }))
                .disabled(player.state.videoId == nil)
            Toggle("Pitch follows speed", systemImage: "waveform.path",
                   isOn: Binding(get: { pitchFollows }, set: { player.setPitchFollows($0) }))
        }
        Button("Car mode", systemImage: "car") { if options == nil { carMode = true } else { pendingCar = true; options = nil } }
        Button(music.isPrivate ? "End private session" : "Private session", systemImage: music.isPrivate ? "eye" : "eye.slash") {
            music.setPrivate(!music.isPrivate)
        }
        Button("Show the YouTube Music page", systemImage: "safari") {
            pendingPage = true
            if options == nil { finishOptions() } else { options = nil }
        }
    }

    private func artwork(_ state: PlaybackState) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let resting = !music.isPlaying && !state.adShowing && nowPlaying != nil
            Artwork(url: music.resumeSong.map { music.resumeCover(of: $0) } ?? state.artworkURL, size: side, corner: 7)
                .shadow(color: .black.opacity(0.45), radius: 22, y: 14)
                .scaleEffect(resting ? 0.86 : 1)
                .animation(.spring(response: 0.45, dampingFraction: 0.75), value: resting)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { HeartFlash(on: heartFlash) }
        }
        .aspectRatio(1, contentMode: .fit)
        .contentShape(Rectangle())
        .offset(x: artworkPull)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: artworkPull)
        .onTapGesture(count: 2) { likeFromArtwork() }
        // Beside the page's own scrolling and the sheet's pull-down, which stay as they were.
        .simultaneousGesture(artworkSwipe)
        .accessibilityElement()
        .accessibilityLabel("Artwork")
        .accessibilityAction(named: "Like") { likeFromArtwork() }
        .accessibilityAction(named: "Next") { music.skipToNext() }
        .accessibilityAction(named: "Previous") { music.skipToPrevious() }
    }

    /// Swipe the artwork left for the next song, right for the previous one (as Spotify); a
    /// short or slanted swipe does nothing.
    private var artworkSwipe: some Gesture {
        DragGesture(minimumDistance: 20)
            .updating($artworkPull) { drag, pull, _ in
                let across = drag.translation.width
                pull = abs(across) > abs(drag.translation.height) * 1.5 ? across * 0.6 : 0
            }
            .onEnded { drag in
                let across = drag.translation.width
                guard !player.state.adShowing, player.state.videoId != nil, abs(across) > 80,
                      abs(across) > abs(drag.translation.height) * 2 else { return }
                if across < 0 { music.skipToNext() } else { music.skipToPrevious() }
                swipes += 1
            }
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
                        Text(title).font(.title2.bold()).lineLimit(1)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .accessibilityHint(item.album.isEmpty ? "Open album" : "Open album \(item.album)")
                } else {
                    Text(title).font(.title2.bold()).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let item, !artist.isEmpty, player.canStream {
                    Button {
                        let name = item.artist.isEmpty ? artist : item.artist
                        screens.openOrPlay(MediaItem(kind: .artist, title: name, artist: name, browseId: item.artistId), music)
                    } label: {
                        HStack(spacing: 6) {
                            Text(artist).lineLimit(1)
                            Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                        .foregroundStyle(Color.white.opacity(0.75))
                    }
                    .accessibilityHint(item.artistId == nil ? "More by this artist" : "Open artist")
                } else {
                    Text(artist).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
                }
            }
            .buttonStyle(.tap)
            if let item { SavePlayingSong(item: item, font: .title) }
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
                               scrubbing: $scrubbing) { player.control(.seek($0)) }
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
        HStack {
            Button("Shuffle", systemImage: "shuffle") { music.toggleShuffle() }
                .font(.title3)
                .foregroundStyle(music.upNext.isShuffled ? Color.appAccent : Color.primary)
                .accessibilityValue(music.upNext.isShuffled ? "On" : "Off")
            Spacer()
            Button("Previous", systemImage: "backward.end.fill") { music.skipToPrevious() }
                .font(.title)
            Spacer()
            Button {
                music.playPause()
            } label: {
                Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Color.black)
                    .offset(x: music.isPlaying ? 0 : 2)
                    .frame(width: 66, height: 66)
                    .background(Color.white, in: Circle())
            }
            .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
            Spacer()
            Button("Next", systemImage: "forward.end.fill") { music.skipToNext() }
                .font(.title)
            Spacer()
            Button("Repeat", systemImage: state.repeatMode == "one" ? "repeat.1" : "repeat") { player.cycleRepeat() }
                .accessibilityValue(state.repeatMode == "one" ? "One song" : state.repeatMode == "all" ? "All" : "Off")
                .font(.title3)
                .foregroundStyle(state.repeatMode == "off" ? Color.primary : Color.appAccent)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.tap)
        .padding(.vertical, 10)
    }

    private var bottomRow: some View {
        HStack(spacing: 0) {
            OutputPicker().frame(width: 44, height: 44)
            Spacer(minLength: 0)
            Button { showLyrics.toggle() } label: {
                ViewThatFits(in: .horizontal) {
                    Label("Lyrics", systemImage: "quote.bubble").font(.subheadline.bold()).fixedSize()
                    Image(systemName: "quote.bubble")
                }
                .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel("Lyrics")
            .accessibilityValue(showLyrics ? "On" : "Off")
            .foregroundStyle(showLyrics ? Color.appAccent : Color.primary)
            .disabled(player.state.videoId == nil)
            Spacer(minLength: 0)
            Menu { SleepOptions() } label: {
                Image(systemName: music.sleepTimer == nil ? "moon.zzz" : "moon.zzz.fill")
                    .foregroundStyle(music.sleepTimer == nil ? Color.primary : Color.appAccent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(music.sleepTimer == nil ? "Off" : "On")
            if let link = (nowPlaying ?? music.resumeSong)?.shareLink {
                Spacer(minLength: 0)
                ShareLink(item: link) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }
                    .accessibilityLabel("Share")
            }
            Spacer(minLength: 0)
            Button { screens.showQueue = true } label: {
                Image(systemName: "list.bullet").frame(width: 44, height: 44)
            }
            .accessibilityLabel("Open queue")
        }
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
