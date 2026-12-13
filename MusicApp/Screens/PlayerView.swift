import MusicCore
import SwiftUI

/// The full player (mockup A): big artwork, title and like, scrubber, controls, output, queue.
struct PlayerView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss

    @State private var scrubbing: Double?
    /// Lyrics stay open across songs and player openings, as the Video view does.
    @AppStorage("playerLyrics") private var showLyrics = false
    /// The Video view, remembered between openings of the player.
    @AppStorage("playerVideo") private var wantsVideo = false
    @AppStorage(PlaybackSpeed.pitchKey) private var pitchFollows = false
    @State private var carMode = false
    /// Bumped by a like from a double tap, for the haptic and the heart that flashes.
    @State private var likeTaps = 0
    @State private var heartFlash = false

    private var nowPlaying: MediaItem? { music.nowPlayingItem }

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        VStack(spacing: 0) {
            header
            Spacer(minLength: 12)
            if showLyrics {
                LyricsPanel(item: nowPlaying)
            } else if videoOn {
                videoSquare
            } else {
                artwork(state)
            }
            Spacer(minLength: 20)
            titleRow(state)
            scrubber(state)
            controls(state)
            nextUp
            bottomRow
            statusLine
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
        .background(Color.black.ignoresSafeArea())
        // The app's notices (Undo a skip, a like) sit under this sheet; at the top, clear of the controls.
        .overlay(alignment: .top) { UndoToast().padding(.top, 52) }
        .sheet(isPresented: $screens.showQueue) { QueueView() }
        .sheet(isPresented: $screens.showRelated) { RelatedView(item: nowPlaying) }
        .fullScreenCover(isPresented: $carMode) { CarModeView() }
        .sensoryFeedback(.impact(weight: .light), trigger: likeTaps)
        .onAppear { player.setVideoShown(videoOn) }
        .onChange(of: videoOn) { _, on in player.setVideoShown(on) }
        .onDisappear { player.setVideoShown(false) }
    }

    /// The page's video shows only for a streamed song, and not over the lyrics.
    private var canShowVideo: Bool { player.canStream && !player.playsSavedFile && player.state.videoId != nil }
    private var videoOn: Bool { wantsVideo && !showLyrics && canShowVideo }

    /// The song's video, playing in the page, in place of the artwork; a double tap still likes.
    private var videoSquare: some View {
        VideoSquare(webView: player.webView)
            .allowsHitTesting(false)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { likeFromArtwork() }
            .overlay(alignment: .bottomTrailing) {
                // Experimental: WebKit may refuse it for the page's video.
                Button(player.pictureInPicture ? "Back from Picture in Picture" : "Picture in Picture",
                       systemImage: player.pictureInPicture ? "pip.exit" : "pip.enter") {
                    player.togglePictureInPicture()
                }
                .labelStyle(.iconOnly)
                .font(.title3)
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(.black.opacity(0.45), in: Circle())
                .padding(8)
            }
            .overlay { HeartFlash(on: heartFlash) }
            .accessibilityElement()
            .accessibilityLabel("Music video")
            .accessibilityAction(named: "Like") { likeFromArtwork() }
            .accessibilityAction(named: player.pictureInPicture ? "Back from Picture in Picture" : "Picture in Picture") {
                player.togglePictureInPicture()
            }
    }

    /// The app's next song (queued or the phone list's), when it knows it, and the two after it
    /// (Qobuz's queue peek); opens the queue.
    @ViewBuilder
    private var nextUp: some View {
        let upcoming = music.upNext.upcoming(3)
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
            .buttonStyle(.plain)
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
            Spacer()
            VStack(spacing: 2) {
                Text("PLAYING FROM").font(.caption2).foregroundStyle(.secondary)
                Text(music.playingFrom ?? "YouTube Music").font(.footnote.bold()).lineLimit(1)
            }
            Spacer()
            Menu {
                if let item = nowPlaying { ItemActions(item: item) }
                if let item = nowPlaying, item.videoId != nil {
                    let position = player.state.position
                    Button("Bookmark \(formatTime(position))", systemImage: "bookmark") { library.addBookmark(item, at: position) }
                    if let link = item.shareLink(at: position) {
                        ShareLink(item: link) { Label("Share from \(formatTime(position))", systemImage: "square.and.arrow.up") }
                    }
                }
                sleepMenu
                Menu("Speed: \(PlaybackSpeed.label(player.speed))", systemImage: "gauge.with.dots.needle.67percent") {
                    Picker("Speed", selection: Binding(get: { player.speed }, set: { player.setSpeed($0) })) {
                        ForEach(PlaybackSpeed.choices, id: \.self) { Text(PlaybackSpeed.label($0)).tag($0) }
                    }
                    Toggle("Pitch follows speed", systemImage: "waveform.path",
                           isOn: Binding(get: { pitchFollows }, set: { player.setPitchFollows($0) }))
                }
                Button("Car mode", systemImage: "car") { carMode = true }
                Button(music.isPrivate ? "End private session" : "Private session", systemImage: music.isPrivate ? "eye" : "eye.slash") {
                    music.setPrivate(!music.isPrivate)
                }
                Button("Show the YouTube Music page", systemImage: "safari") {
                    dismiss()
                    screens.showPage = true
                }
            } label: {
                Image(systemName: "ellipsis").font(.title3).frame(width: 44, height: 44)
            }
            .accessibilityLabel("More")
        }
        .padding(.top, 8)
    }

    private func artwork(_ state: PlaybackState) -> some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            Artwork(url: state.artworkURL, size: side, corner: 10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay { HeartFlash(on: heartFlash) }
        }
        .aspectRatio(1, contentMode: .fit)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { likeFromArtwork() }
        .accessibilityElement()
        .accessibilityLabel("Artwork")
        .accessibilityAction(named: "Like") { likeFromArtwork() }
    }

    /// A double tap on the artwork likes the song (never unlikes it) and flashes a heart.
    private func likeFromArtwork() {
        guard let item = nowPlaying else { return }
        if !library.isLiked(item.videoId) { library.toggleLike(item) }
        likeTaps += 1
        withAnimation(.easeOut(duration: 0.15)) { heartFlash = true }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            withAnimation(.easeIn(duration: 0.25)) { heartFlash = false }
        }
    }

    private func titleRow(_ state: PlaybackState) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(state.adShowing ? "Skipping an ad…" : (state.title.isEmpty ? "Nothing playing" : state.title))
                    .font(.title2.bold()).lineLimit(1)
                Text(state.adShowing ? "Muted until it ends" : state.artist)
                    .font(.body).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let item = nowPlaying {
                let liked = library.isLiked(item.videoId)
                Button(liked ? "Remove from liked songs" : "Like", systemImage: liked ? "heart.fill" : "heart") {
                    library.toggleLike(item)
                    likeTaps += 1
                }
                .labelStyle(.iconOnly)
                .font(.title2)
                .foregroundStyle(liked ? Color.appAccent : .primary)
            }
        }
    }

    private func scrubber(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let length = max(state.duration, 1)
            let shown = scrubbing ?? min(player.position(at: context.date), length)
            VStack(spacing: 2) {
                Slider(
                    value: Binding(get: { shown }, set: { scrubbing = $0 }),
                    in: 0...length,
                    onEditingChanged: { editing in
                        if !editing, let target = scrubbing {
                            player.control(.seek(target))
                            scrubbing = nil
                        }
                    })
                    .disabled(state.duration <= 0 || state.adShowing)
                    .accessibilityLabel("Position")
                    .accessibilityValue("\(formatTime(shown)) of \(formatTime(state.duration))")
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
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    Text("-" + formatTime(max(state.duration - shown, 0)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 14)
    }

    private func controls(_ state: PlaybackState) -> some View {
        HStack {
            Button("Shuffle", systemImage: "shuffle") { music.shuffleUpcoming() }
                .font(.title3)
            Spacer()
            Button("Previous", systemImage: "backward.fill") { player.control(.previous) }
                .font(.title)
            Spacer()
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.circle.fill" : "play.circle.fill") {
                player.control(.toggle)
            }
            .font(.system(size: 68))
            .foregroundStyle(Color.appAccent)
            Spacer()
            Button("Next", systemImage: "forward.fill") { music.skipToNext() }
                .font(.title)
            Spacer()
            Button("Repeat", systemImage: state.repeatMode == "one" ? "repeat.1" : "repeat") { player.command("repeat") }
                .accessibilityValue(state.repeatMode == "one" ? "One song" : state.repeatMode == "all" ? "All" : "Off")
                .font(.title3)
                .foregroundStyle(state.repeatMode == "off" ? Color.primary : Color.appAccent)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.vertical, 10)
    }

    private var bottomRow: some View {
        let state = player.state
        return HStack {
            OutputPicker().frame(width: 44, height: 44)
            Spacer()
            Button("Lyrics", systemImage: showLyrics ? "quote.bubble.fill" : "quote.bubble") { showLyrics.toggle() }
                .foregroundStyle(showLyrics ? Color.appAccent : Color.primary)
                .accessibilityAddTraits(showLyrics ? .isSelected : [])
                .disabled(state.videoId == nil)
            Spacer()
            Button("Video", systemImage: videoOn ? "play.rectangle.fill" : "play.rectangle") {
                if showLyrics, wantsVideo { showLyrics = false } else { wantsVideo.toggle() }
                if wantsVideo { showLyrics = false }
            }
            .foregroundStyle(videoOn ? Color.appAccent : Color.primary)
            .accessibilityAddTraits(videoOn ? .isSelected : [])
            .disabled(!canShowVideo)
            Spacer()
            Button("Related", systemImage: "square.stack") { screens.showRelated = true }
                .disabled(state.videoId == nil)
            Spacer()
            Menu { sleepOptions } label: {
                Image(systemName: music.sleepTimer == nil ? "moon.zzz" : "moon.zzz.fill")
                    .foregroundStyle(music.sleepTimer == nil ? Color.primary : Color.appAccent)
            }
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(music.sleepTimer == nil ? "Off" : "On")
            Spacer()
            Button("Queue", systemImage: "list.bullet") { screens.showQueue = true }
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.plain)
    }

    private var sleepMenu: some View {
        Menu("Sleep timer", systemImage: "moon.zzz") { sleepOptions }
    }

    @ViewBuilder
    private var sleepOptions: some View {
        Section("Pause music after") {
            ForEach([15, 30, 45, 60, 90], id: \.self) { minutes in
                Button("\(minutes) minutes") { music.setSleepTimer(.at(Date().addingTimeInterval(Double(minutes) * 60))) }
            }
            Button("End of this song") { music.setSleepTimer(.songs(1)) }
            ForEach([3, 5], id: \.self) { count in
                Button("After \(count) songs") { music.setSleepTimer(.songs(count)) }
            }
            if music.upNext.isPhoneList {
                Button("End of \(music.upNext.contextName ?? "this list")") { music.setSleepTimer(.endOfList) }
            }
            // A running timer can be stretched without starting over.
            switch music.sleepTimer {
            case .at(let date):
                Button("Add 10 minutes", systemImage: "plus") { music.setSleepTimer(.at(max(date, Date()).addingTimeInterval(600))) }
            case .songs:
                Button("One more song", systemImage: "plus") { music.setSleepTimer(.songs((music.sleepSongsLeft ?? 1) + 1)) }
            case .endOfList, nil:
                EmptyView()
            }
            if music.sleepTimer != nil {
                Button("Turn off", role: .destructive) { music.setSleepTimer(nil) }
            }
        }
    }

    private var statusLine: some View {
        let today = player.adTally.counts(on: Date())
        let ads = player.settings.adRemoval ? "Ad-free · \(today.removed) removed today" : "Ad removal off"
        let locked = player.settings.keepAlive ? " · Plays when locked" : ""
        var sleep = ""
        switch music.sleepTimer {
        case .at(let date): sleep = " · Sleep at " + date.formatted(date: .omitted, time: .shortened)
        case .songs:
            let left = music.sleepSongsLeft ?? 1
            sleep = left <= 1 ? " · Sleep after this song" : " · Sleep after \(left) songs"
        case .endOfList: sleep = " · Sleep at the end of the list"
        case nil: break
        }
        let privateList = nowPlaying.map { music.playsPrivately($0) } ?? false
        let privately = music.isPrivate ? " · Private session" : privateList ? " · Plays kept private" : ""
        return Text(ads + locked + sleep + privately)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }
}

/// The heart that flashes over the artwork or video when a double tap likes the song.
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
