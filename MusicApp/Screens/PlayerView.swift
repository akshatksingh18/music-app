import MusicCore
import SwiftUI

/// The full player: the artwork blurred behind (Apple Music's), big artwork that eases back
/// while paused, title and like, the bar, a big round play button (Spotify's), Up next · Lyrics ·
/// Related tabs (YouTube Music's); scrolled down, cards for the lyrics, queue and artist.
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
    /// Bumped by a like from a double tap, for the haptic and the heart that flashes.
    @State private var likeTaps = 0
    @State private var heartFlash = false

    private var nowPlaying: MediaItem? { music.nowPlayingItem }

    var body: some View {
        @Bindable var screens = screens
        let state = player.state
        ScrollView {
            LazyVStack(spacing: 0) {
                page(state)
                    .containerRelativeFrame(.vertical)
                PlayerCards(item: nowPlaying, lyricsShown: showLyrics)
                    .padding(.bottom, 32)
            }
        }
        .scrollIndicators(.hidden)
        .background { PlayerBackdrop() }
        // The app's notices (Undo a skip, a like) sit under this sheet; at the top, clear of the controls.
        .overlay(alignment: .top) { UndoToast().padding(.top, 52) }
        .sheet(isPresented: $screens.showQueue) { QueueView() }
        .sheet(isPresented: $screens.showRelated) { RelatedView(item: nowPlaying) }
        .fullScreenCover(isPresented: $carMode) { CarModeView() }
        .sensoryFeedback(.impact(weight: .light), trigger: likeTaps)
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
            let resting = !state.isPlaying && !state.adShowing && !state.title.isEmpty
            Artwork(url: state.artworkURL, size: side, corner: 12)
                .shadow(color: .black.opacity(0.45), radius: 22, y: 14)
                .scaleEffect(resting ? 0.86 : 1)
                .animation(.spring(response: 0.45, dampingFraction: 0.75), value: resting)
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
                    .font(.title2.weight(.heavy)).lineLimit(1)
                Text(state.adShowing ? "Muted until it ends" : state.artist)
                    .font(.body).foregroundStyle(Color.white.opacity(0.7)).lineLimit(1)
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
        // Redrawn every frame while playing (up to 30 a second), so the bar glides as the lock
        // screen's does instead of stepping.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !state.isPlaying)) { context in
            let length = max(state.duration, 1)
            let shown = scrubbing ?? min(player.position(at: context.date), length)
            VStack(spacing: 0) {
                PlayerScrubber(position: shown, length: length, enabled: state.duration > 0 && !state.adShowing,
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
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    Text("-" + formatTime(max(state.duration - shown, 0)))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Color.white.opacity(0.65))
            }
        }
        .padding(.top, 10)
    }

    private func controls(_ state: PlaybackState) -> some View {
        HStack {
            Button("Shuffle", systemImage: "shuffle") { music.shuffleUpcoming() }
                .font(.title3)
            Spacer()
            Button("Previous", systemImage: "backward.fill") { player.control(.previous) }
                .font(.title)
            Spacer()
            Button {
                player.control(.toggle)
            } label: {
                Image(systemName: state.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Color.black)
                    .offset(x: state.isPlaying ? 0 : 2)
                    .frame(width: 72, height: 72)
                    .background(Color.white, in: Circle())
            }
            .accessibilityLabel(state.isPlaying ? "Pause" : "Play")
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
            HStack(spacing: 20) {
                tab("Up next", on: false) { screens.showQueue = true }
                tab("Lyrics", on: showLyrics) { showLyrics.toggle() }
                    .disabled(state.videoId == nil)
                tab("Related", on: false) { screens.showRelated = true }
                    .disabled(state.videoId == nil)
            }
            Spacer()
            Menu { sleepOptions } label: {
                Image(systemName: music.sleepTimer == nil ? "moon.zzz" : "moon.zzz.fill")
                    .foregroundStyle(music.sleepTimer == nil ? Color.primary : Color.appAccent)
            }
            .accessibilityLabel("Sleep timer")
            .accessibilityValue(music.sleepTimer == nil ? "Off" : "On")
            .frame(width: 44, height: 44)
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .buttonStyle(.plain)
    }

    /// One of the Up next · Lyrics · Related tabs (YouTube Music's); Lyrics stays underlined while open.
    private func tab(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.5)
                .foregroundStyle(on ? Color.white : Color.white.opacity(0.6))
                .padding(.vertical, 8)
                .overlay(alignment: .bottom) {
                    Capsule().fill(Color.white).frame(height: 2).opacity(on ? 1 : 0)
                }
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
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
