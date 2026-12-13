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
    @State private var showLyrics = false
    /// The Video view, remembered between openings of the player.
    @AppStorage("playerVideo") private var wantsVideo = false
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
        .sheet(isPresented: $screens.showQueue) { QueueView() }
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
            .overlay {
                Image(systemName: "heart.fill")
                    .font(.system(size: 90))
                    .foregroundStyle(Color.appAccent)
                    .opacity(heartFlash ? 0.9 : 0)
                    .scaleEffect(heartFlash ? 1 : 0.6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .accessibilityElement()
            .accessibilityLabel("Music video")
            .accessibilityAction(named: "Like") { likeFromArtwork() }
    }

    /// The app's next song (queued or the phone list's), when it knows it; opens the queue.
    @ViewBuilder
    private var nextUp: some View {
        if let next = music.upNext.next {
            Button { screens.showQueue = true } label: {
                HStack(spacing: 6) {
                    Text("Next").font(.caption.bold()).foregroundStyle(Color.appAccent)
                    Text(next.artist.isEmpty ? next.title : "\(next.title) · \(next.artist)")
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
            .accessibilityLabel("Next: \(next.title)\(next.artist.isEmpty ? "" : " by \(next.artist)")")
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
                sleepMenu
                Menu("Speed: \(PlaybackSpeed.label(player.speed))", systemImage: "gauge.with.dots.needle.67percent") {
                    Picker("Speed", selection: Binding(get: { player.speed }, set: { player.setSpeed($0) })) {
                        ForEach(PlaybackSpeed.choices, id: \.self) { Text(PlaybackSpeed.label($0)).tag($0) }
                    }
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
                .overlay {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 90))
                        .foregroundStyle(Color.appAccent)
                        .opacity(heartFlash ? 0.9 : 0)
                        .scaleEffect(heartFlash ? 1 : 0.6)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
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
            Button("Next", systemImage: "forward.fill") { player.control(.next) }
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
        let privately = music.isPrivate ? " · Private session" : ""
        return Text(ads + locked + sleep + privately)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.top, 8)
    }
}

/// The mini player above the tab bar; tap it for the full player.
struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    @State private var swipes = 0

    /// The last song played, offered when nothing is playing yet.
    private var resume: MediaItem? {
        guard player.state.title.isEmpty else { return nil }
        return music.resumePoint?.item ?? library.library.history.first?.item
    }

    var body: some View {
        let state = player.state
        HStack(spacing: 10) {
            Artwork(url: resume?.thumbnail ?? state.artworkURL, size: 32, corner: 5)
            VStack(alignment: .leading, spacing: 0) {
                Text(state.adShowing ? "Skipping an ad…" : (resume.map { "Resume: \($0.title)" } ?? (state.title.isEmpty ? "Not playing" : state.title)))
                    .font(.footnote.bold()).lineLimit(1)
                if let resume, !resume.artist.isEmpty {
                    Text(resume.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                } else if !state.artist.isEmpty, !state.adShowing {
                    Text(state.artist).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            // VoiceOver: the song is one button that opens the player; the swipes are actions.
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens the player")
            .accessibilityAction { screens.showPlayer = true }
            .accessibilityAction(named: "Previous song") { player.control(.previous) }
            .accessibilityAction(named: "Next song") { player.control(.next) }
            Spacer(minLength: 0)
            Button(state.isPlaying ? "Pause" : "Play", systemImage: state.isPlaying ? "pause.fill" : "play.fill") {
                if resume != nil {
                    music.resume()
                } else {
                    player.control(.toggle)
                }
            }
            .font(.title3)
            Button("Next", systemImage: "forward.fill") { player.control(.next) }
                .font(.body)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .overlay(alignment: .bottom) { progress(state) }
        .contentShape(Rectangle())
        .onTapGesture { screens.showPlayer = true }
        // Long-press for the song's menu (like, add to playlist, go to album…) without opening the player.
        .contextMenu {
            if !state.adShowing, let item = music.nowPlayingItem { ItemActions(item: item) }
        }
        // Swipe left for the next song, right for the previous one; a short swipe does nothing.
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { drag in
                guard resume == nil, abs(drag.translation.width) > 60,
                      abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                player.control(drag.translation.width < 0 ? .next : .previous)
                swipes += 1
            }
        )
        .sensoryFeedback(.selection, trigger: swipes)
    }

    /// A thin line showing how far into the song it is.
    private func progress(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geometry in
                let fraction = state.duration > 0 ? min(player.position(at: context.date) / state.duration, 1) : 0
                Rectangle().fill(Color.appAccent).frame(width: geometry.size.width * fraction, height: 2)
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .opacity(state.duration > 0 && !state.adShowing ? 1 : 0)
    }
}
