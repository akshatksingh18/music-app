import AVFoundation
import Network
import MusicCore
import Observation
import SwiftUI
import WebKit

/// Owns the one web view running YouTube Music, the page scripts and request rules, the audio
/// session, the keep-alive loop and background watchdog, the lock screen and the phase 0 test
/// counters.
@MainActor
@Observable
final class PlayerController {
    static let homeURL = URL(string: "https://music.youtube.com/")!
    /// Appended to WebKit's user agent so it reads exactly like Safari's.
    static let safariSuffix = "Version/26.0 Mobile/15E148 Safari/604.1"
    static let scriptFiles = ["core", "adprune", "background", "api", "bridge", "adskip", "datasaver", "skips", "speed"]
    static let adScriptFiles: Set<String> = ["adprune", "adskip"]
    static let tickInterval: TimeInterval = 5

    var state = PlaybackState()
    @ObservationIgnored var albumCovers: [String: URL] = [:]  // See `withAlbumCover`.
    var counters: TestCounters
    private(set) var log: EventLog
    /// Set here and by the background watchdog (`+Background`).
    var isLoading = true
    private(set) var loadError: String?
    /// Whether iOS reports a working internet connection (Network framework; nothing is sent).
    private(set) var isOnline = true
    /// The connection is mobile data or a personal hotspot (iOS's "expensive" path).
    private(set) var onMobileData = false
    private(set) var settings: TestSettings
    var keepAliveRunning = false
    private(set) var isBackground = false
    var adTally = DailyAdTally.load()

    /// A new song started (for history). Set by MusicService.
    @ObservationIgnored var onTrackStarted: ((MediaItem) -> Void)?
    /// The page played the app's queued song in place of its own next one.
    @ObservationIgnored var onUpNextStarted: ((String) -> Void)?
    /// A page load finished: the page scripts start empty, so the app's queue is sent again.
    @ObservationIgnored var onPageReady: (() -> Void)?
    /// A song played long enough to count (`ListenRule`), once per play. Set by MusicService.
    @ObservationIgnored var onListened: ((MediaItem) -> Void)?
    /// Previous pressed (app, lock screen, Siri): true when MusicService handled it itself.
    @ObservationIgnored var onPrevious: (() -> Bool)?
    /// Play pressed: true when no song is in the page and MusicService started the last one.
    @ObservationIgnored var onPlay: (() -> Bool)?

    let webView: WKWebView
    /// Copies songs as the page plays them (Tests shows each try); whole ones go to Downloads.
    let offline = OfflineTest()
    /// Songs saved for offline listening.
    let downloads: Downloads
    /// Downloads the songs, albums and playlists Akshat asks for, on a hidden second page.
    let downloader: Downloader
    /// A saved song is playing from its file instead of the page.
    var playsSavedFile = false
    /// Next pressed, or a saved song ended, while saved songs play: MusicService picks the next.
    @ObservationIgnored var onSavedNext: (() -> Void)?
    /// The connection came back (waiting listens go to ListenBrainz).
    @ObservationIgnored var onBackOnline: (() -> Void)?
    @ObservationIgnored let saved = SavedPlayer()
    /// Failed loads tried again by themselves (`PageRecovery`), and the wait running.
    @ObservationIgnored var pageRecovery = PageRecovery()
    @ObservationIgnored private var retryTask: Task<Void, Never>?
    @ObservationIgnored var savedStartedAt = Date.distantPast
    /// Downloads that would not play, in a row (`FailedPlays`).
    @ObservationIgnored var failedPlays = FailedPlays()

    @ObservationIgnored let proxy: WebEventProxy
    @ObservationIgnored let nowPlaying = NowPlayingCenter()
    @ObservationIgnored let keepAlive = KeepAlive()
    @ObservationIgnored var rules: WKContentRuleList?
    @ObservationIgnored var observers: [NSObjectProtocol] = []
    @ObservationIgnored var timer: Timer?
    @ObservationIgnored var intent = PlaybackIntent()
    /// Music paused by headphones or the car going away, to resume when they come back.
    @ObservationIgnored var reconnect = ReconnectResume()
    @ObservationIgnored var interrupted = InterruptionResume()
    /// When a saved song last stopped playing (`InterruptionResume.wasPlaying`).
    @ObservationIgnored var savedStoppedAt: Date?
    @ObservationIgnored var watchdog = BackgroundWatchdog()
    @ObservationIgnored var backgroundRun: BackgroundRun
    @ObservationIgnored var lastStateAt: Date?
    /// The page is told it is away as soon as the app leaves the front (inactive too), not only
    /// in the background; `awayAt` is when, and `pageStoppedAt` when the page last stopped.
    @ObservationIgnored var pageAway = false
    @ObservationIgnored var awayAt: Date?
    @ObservationIgnored var pageStoppedAt: Date?
    @ObservationIgnored var lastRecordedVideoId: String?
    /// Whether the page's address and names are the same song's (`updateState`).
    @ObservationIgnored var songChange = SongChange()
    @ObservationIgnored var settleTask: Task<Void, Never>?
    /// Where the last song was: from the last launch until one plays, then kept up to date.
    @ObservationIgnored var lastPoint = ResumePoint.load()
    /// Repeat (off, all, one), the app's own: the page on a phone has no repeat button.
    @ObservationIgnored var repeatMode = "off"
    /// Repeat changed: MusicService refills or ends its list.
    @ObservationIgnored var onRepeatChanged: (() -> Void)?
    /// SponsorBlock's parts to skip, by video, for this session (`PlayerController+Skips`).
    @ObservationIgnored var skipCache: [String: [SkipSegment]] = [:]
    @ObservationIgnored var skipTask: Task<Void, Never>?
    @ObservationIgnored var restorePoint: RestorePoint?
    @ObservationIgnored var pendingRestore: RestorePoint?
    @ObservationIgnored var pendingSeek: (videoId: String, position: Double)?
    /// The last seek's place, shown on the bar until the player reports it (`SeekHold`).
    var seekHold: SeekHold?
    /// Where long mixes were left (`LongPlaces`), to carry on there.
    @ObservationIgnored var longPlaces = LongPlaces.load()
    /// Settings or places launch could not read (before the first unlock): read again in front,
    /// never saved over before (`readSettingsAgain`).
    @ObservationIgnored var settingsUnread = TestSettings.saved() == nil
    @ObservationIgnored var longPlacesUnread = LongPlaces.saved() == nil
    @ObservationIgnored var listenedVideoId: String?
    /// The song last scrobbled (`ScrobbleRule`), and the callback with when it started.
    @ObservationIgnored var scrobbledVideoId: String?
    /// The speed songs play at (`PlayerController+Speed.swift`).
    var speed = PlaybackSpeed.usual
    var songSpeeds = SongSpeeds.load()
    @ObservationIgnored var onScrobble: ((MediaItem, Date) -> Void)?
    @ObservationIgnored var resumeSavedAt = Date.distantPast
    @ObservationIgnored var crashRecorder: CrashRecorder?
    @ObservationIgnored let pathMonitor = NWPathMonitor()
    /// The blocklist is compiled and the page scripts are installed.
    @ObservationIgnored var startedUp = false

    init() {
        counters = TestCounters.load()
        log = EventLog.load()
        settings = TestSettings.load()
        backgroundRun = BackgroundRun(longest: TestCounters.load().longestBackgroundPlay)
        let downloads = Downloads()
        self.downloads = downloads
        downloader = Downloader(downloads: downloads)

        let proxy = WebEventProxy()
        self.proxy = proxy
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.allowsPictureInPictureMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.applicationNameForUserAgent = Self.safariSuffix
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(proxy, contentWorld: .page, name: "musicApp")
        webView = WKWebView(frame: .zero, configuration: configuration)
        // Off: WebKit's swipe-back recognizers are the web view's extra gestures, and UIKit's
        // touch delivery crashed with them on iOS 27. The page has its own back.
        webView.allowsBackForwardNavigationGestures = false
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy

        proxy.onMessage = { [weak self] body in self?.handle(body) }
        proxy.onFinish = { [weak self] in
            self?.isLoading = false
            self?.loadError = nil
            self?.pageRecovery.loaded()
            self?.onPageReady?()
        }
        proxy.onFail = { [weak self] error in
            self?.isLoading = false
            self?.loadError = error.localizedDescription
            self?.record("Page failed: \(error.localizedDescription)")
            self?.retryAfterFailure()
        }
        proxy.onCrash = { [weak self] in self?.pageCrashed() }

        observeAudioSession()
        watchConnection()
        offline.log = { [weak self] text in self?.record(text) }
        wireSaved()
        wireDownloader()
        crashRecorder = CrashRecorder { [weak self] lines in
            Task { @MainActor in lines.forEach { self?.record($0) } }
        }
        Task { await start() }
    }

    // MARK: Connection

    /// Follows the connection; when it comes back after the page failed to load, reloads it.
    private func watchConnection() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            let expensive = path.isExpensive
            Task { @MainActor in self?.connectionChanged(online: online, expensive: expensive) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "music-app.connection"))
    }

    private func connectionChanged(online: Bool, expensive: Bool) {
        if expensive != onMobileData {
            onMobileData = expensive
            downloader.conditionsChanged()
        }
        guard online != isOnline else { return }
        isOnline = online
        record(online ? "Back online" : "Offline")
        downloader.conditionsChanged()
        if online {
            downloads.fetchMissingArtwork()
            onBackOnline?()
        }
        if online, loadError != nil {
            record("Reloading the page after the connection came back")
            reload()
        }
    }

    // MARK: Lifecycle

    private func start() async {
        activateAudioSession()
        rules = await compileRules()
        applyLockScreenSetting()
        installScripts()
        record("Started \(Self.versionText)")
        webView.load(URLRequest(url: Self.homeURL))
        startedUp = true
        downloader.conditionsChanged()
        if isOnline { downloads.fetchMissingArtwork() }
        timer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func sceneChanged(to phase: ScenePhase) {
        // Away for the page from the first moment the app leaves the front (the app switcher,
        // Control Center, another app), so a pause WebKit makes on the way out is undone at once;
        // back in front, music that stopped as the app left plays again.
        let away = phase != .active
        if away != pageAway {
            pageAway = away
            run("window.__musicApp && window.__musicApp.setBackground(\(away))")
            if away {
                awayAt = Date()
            } else {
                resumeAfterAway()
                awayAt = nil
            }
        }
        let background = phase == .background
        guard background != isBackground else { return }
        isBackground = background
        watchdog.reset()
        record(background ? "App in the background" : "App back in front")
        if !background { run("window.__musicApp && window.__musicApp.sendState && window.__musicApp.sendState()") }
        downloader.conditionsChanged()
        tick()
    }

    /// A load failed while online: try again by itself after `PageRecovery`'s wait, unless it
    /// loaded or the connection went meanwhile.
    private func retryAfterFailure() {
        guard let wait = pageRecovery.loadFailed(online: isOnline) else { return }
        record("Trying the page again in \(Int(wait)) s")
        retryTask?.cancel()
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.loadError != nil, self.isOnline else { return }
            self.reload(byItself: true)
        }
    }

    /// The page stopped and is left for Try again, with the "did not load" notice.
    func showLoadError(_ message: String) {
        isLoading = false
        loadError = message
    }

    /// Reloads the page. Try again and a returning connection start `PageRecovery`'s counts
    /// over; its own retries keep them, so they still stop.
    func reload(byItself: Bool = false) {
        isLoading = true
        loadError = nil
        if !byItself {
            retryTask?.cancel()
            pageRecovery.triedAgain()
        }
        // A page that never loaded has nothing to reload: load the home page instead.
        if webView.url == nil {
            webView.load(URLRequest(url: Self.homeURL))
        } else {
            webView.reload()
        }
    }

    func goHome() {
        isLoading = true
        webView.load(URLRequest(url: Self.homeURL))
    }

    /// On screen, so unlocked: the switches and long-mix places launch could not read are read
    /// now (switches as saved, places merged with the ones noted since).
    func readSettingsAgain() {
        if lastPoint == nil { lastPoint = ResumePoint.load() }
        if settingsUnread {
            settingsUnread = false
            if let saved = TestSettings.saved() { updateSettings(saved) }
        }
        if longPlacesUnread {
            longPlacesUnread = false
            if let saved = LongPlaces.saved() { longPlaces = longPlaces.recovered(saved) }
            longPlaces.save()
        }
    }

    func updateSettings(_ newValue: TestSettings) {
        guard newValue != settings else { return }
        let old = settings
        settings = newValue
        settings.save()
        if old.ownLockScreen != newValue.ownLockScreen { applyLockScreenSetting() }
        if old.keepAlive != newValue.keepAlive { tick() }
        if old.skipNonMusic != newValue.skipNonMusic { skipSettingChanged() }
        if old.updatePageScripts != newValue.updatePageScripts, !newValue.updatePageScripts {
            PageScripts.removeKept()
            record("Page script updates off; the app's own scripts run from the next launch")
        }
        if old.downloadOnMobileData != newValue.downloadOnMobileData || old.offlineMode != newValue.offlineMode {
            downloader.conditionsChanged()
        }
        if old.offlineMode != newValue.offlineMode {
            record("Offline mode \(newValue.offlineMode ? "on: only downloads play" : "off")")
            if newValue.offlineMode, !playsSavedFile {
                call("pause")
                // The background layers must not resume the page while offline mode is on.
                intent.userPaused()
            }
        }
        if old.keepPlayedSongs != newValue.keepPlayedSongs {
            installScripts()
            record("Keeping played songs \(newValue.keepPlayedSongs ? "on" : "off"); page reloaded")
            reload()
        }
        if old.adRemoval != newValue.adRemoval {
            installScripts()
            record("Ad removal \(newValue.adRemoval ? "on" : "off"); page reloaded")
            reload()
        }
    }

    func resetTests() {
        counters = TestCounters()
        counters.save()
        backgroundRun = BackgroundRun()
        log.clear()
        record("Counters and log cleared")
    }

    // MARK: Commands

    func send(_ command: NowPlayingCenter.Command) {
        if case .seek(let seconds) = command {
            seekHold = SeekHold(videoId: state.videoId, target: seconds, at: Date())
        }
        if saved.isActive {
            sendSaved(command)
            return
        }
        switch command {
        case .play: call("play")
        case .pause: call("pause")
        case .toggle: call("toggle")
        case .next: call("next")
        case .previous: call("previous")
        case .seek(let seconds): call("seek", value: seconds)
        }
    }

    /// Repeat: off, all, one, in turn. Repeat one starts the song again here for saved songs and
    /// in the page script for the page's; repeat all is the app's list starting again.
    func cycleRepeat() {
        repeatMode = repeatMode == "off" ? "all" : repeatMode == "all" ? "one" : "off"
        state.repeatMode = repeatMode
        sendRepeat()
        onRepeatChanged?()
    }

    /// Tells the page script, now and whenever it reports another mode (a reloaded page).
    func sendRepeat() {
        run("window.__musicApp && window.__musicApp.setRepeat && window.__musicApp.setRepeat('\(repeatMode)')")
    }

    /// Starts a song and moves to `position` once it plays (Resume after a restart).
    func play(videoId: String, playlistId: String?, startAt position: Double) {
        // The page came back at this song without playing it, and ignores being asked for the
        // song it shows: open it again and carry on from there.
        if !settings.offlineMode, state.title.isEmpty, state.videoId == videoId,
           let point = RestorePoint(pageURL: state.pageURL, position: position) {
            stopSaved()
            pendingSeek = nil
            pendingRestore = point
            isLoading = true
            intent.userPlayed(now: Date())
            webView.load(URLRequest(url: point.url))
            return
        }
        pendingSeek = position > 3 ? (videoId, position) : nil
        play(videoId: videoId, playlistId: playlistId)
    }

    /// Starts a song (with its list or radio) or a list in the page; a saved song playing stops.
    func play(videoId: String?, playlistId: String?) {
        // Offline mode streams nothing: a downloaded song plays from the phone, others not at all.
        if settings.offlineMode {
            pendingSeek = nil
            if let videoId, downloads.contains(videoId) {
                playSaved(videoId)
            } else {
                record("Offline mode: only downloaded songs play")
            }
            return
        }
        stopSaved()
        var target: [String: Any] = [:]
        if let videoId { target["videoId"] = videoId }
        if let playlistId { target["playlistId"] = playlistId }
        guard !target.isEmpty else { return }
        intent.userPlayed(now: Date())
        Task {
            do {
                _ = try await webView.callAsyncJavaScript(
                    "return Boolean(window.__musicApp && window.__musicApp.play(target))",
                    arguments: ["target": target], in: nil, contentWorld: .page)
            } catch {
                record("Could not start playback: \(Self.describe(error))")
            }
        }
    }

    /// The song the page plays in place of its own next one; nil clears it.
    func setUpNext(_ item: MediaItem?) {
        let target: Any = item?.videoId.map { ["videoId": $0] as [String: Any] } ?? NSNull()
        Task {
            _ = try? await webView.callAsyncJavaScript(
                "if (window.__musicApp && window.__musicApp.setUpNext) window.__musicApp.setUpNext(target)",
                arguments: ["target": target], in: nil, contentWorld: .page)
        }
    }

    /// A YouTube Music API call made by the page with its session; returns the response text.
    func request(_ endpoint: String, body: [String: Any]) async throws -> String {
        try await waitForPage()
        let result = try await webView.callAsyncJavaScript(
            "return await window.__musicApp.request(endpoint, body)",
            arguments: ["endpoint": endpoint, "body": body], in: nil, contentWorld: .page)
        guard let text = result as? String else { throw PageError.noAnswer }
        return text
    }

    /// Where the song is now: the last reported position plus the time since, while playing.
    func position(at date: Date) -> Double {
        var place = state.position
        if state.isPlaying, let lastStateAt { place += date.timeIntervalSince(lastStateAt) * speed }
        if let seekHold {
            place = seekHold.position(reported: place, videoId: state.videoId, playing: state.isPlaying, speed: speed, at: date)
        }
        return state.duration > 0 ? min(place, state.duration) : place
    }

    /// The message a page script error carries, or the error's own description.
    static func describe(_ error: Error) -> String {
        let info = (error as NSError).userInfo
        guard let message = info["WKJavaScriptExceptionMessage"] as? String else { return error.localizedDescription }
        return message.hasPrefix("Error: ") ? String(message.dropFirst(7)) : message
    }

    enum PageError: LocalizedError {
        case noAnswer, loading, notOpen
        var errorDescription: String? {
            switch self {
            case .noAnswer: "The page did not answer"
            case .loading: "YouTube Music is still loading"
            case .notOpen: "YouTube Music is not open"
            }
        }
    }

    func call(_ name: String, value: Double = 0) {
        run("window.__musicApp && window.__musicApp.command && window.__musicApp.command('\(name)', \(value))")
    }

    func run(_ script: String) {
        webView.evaluateJavaScript(script + "; void 0", completionHandler: nil)
    }

    // MARK: Log

    func record(_ text: String) {
        log.add(text)
    }

    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
