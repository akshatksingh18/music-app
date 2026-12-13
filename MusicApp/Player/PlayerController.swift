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
    static let scriptFiles = ["core", "adprune", "background", "api", "bridge", "adskip", "datasaver", "video", "skips", "speed"]
    static let adScriptFiles: Set<String> = ["adprune", "adskip"]
    static let tickInterval: TimeInterval = 5

    var state = PlaybackState()
    var counters: TestCounters
    private(set) var log: EventLog
    private(set) var isLoading = true
    private(set) var loadError: String?
    /// Whether iOS reports a working internet connection (Network framework; nothing is sent).
    private(set) var isOnline = true
    /// The connection is mobile data or a personal hotspot (iOS's "expensive" path).
    private(set) var onMobileData = false
    private(set) var settings: TestSettings
    private(set) var keepAliveRunning = false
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
    @ObservationIgnored let saved = SavedPlayer()
    @ObservationIgnored var savedStartedAt = Date.distantPast

    @ObservationIgnored let proxy: WebEventProxy
    @ObservationIgnored let nowPlaying = NowPlayingCenter()
    @ObservationIgnored let keepAlive = KeepAlive()
    @ObservationIgnored var rules: WKContentRuleList?
    @ObservationIgnored var observers: [NSObjectProtocol] = []
    @ObservationIgnored var timer: Timer?
    @ObservationIgnored var intent = PlaybackIntent()
    /// Music paused by headphones or the car going away, to resume when they come back.
    @ObservationIgnored var reconnect = ReconnectResume()
    @ObservationIgnored var watchdog = BackgroundWatchdog()
    @ObservationIgnored var backgroundRun: BackgroundRun
    @ObservationIgnored var lastStateAt: Date?
    /// The page is told it is away as soon as the app leaves the front (inactive too), not only
    /// in the background; `awayAt` is when, and `pageStoppedAt` when the page last stopped.
    @ObservationIgnored var pageAway = false
    /// The player's Video view is on (PlayerController+Video.swift).
    var videoShown = false
    /// The video floats in Picture in Picture (experimental; the page reports it).
    var pictureInPicture = false
    @ObservationIgnored var awayAt: Date?
    @ObservationIgnored var pageStoppedAt: Date?
    @ObservationIgnored var lastRecordedVideoId: String?
    @ObservationIgnored var lastRecordedTrackKey: String?
    /// SponsorBlock's parts to skip, by video, for this session (`PlayerController+Skips`).
    @ObservationIgnored var skipCache: [String: [SkipSegment]] = [:]
    @ObservationIgnored var skipTask: Task<Void, Never>?
    @ObservationIgnored var restorePoint: RestorePoint?
    @ObservationIgnored var pendingRestore: RestorePoint?
    @ObservationIgnored var pendingSeek: (videoId: String, position: Double)?
    /// Where long mixes were left (`LongPlaces`), to carry on there.
    @ObservationIgnored var longPlaces = LongPlaces.load()
    @ObservationIgnored var listenedVideoId: String?
    /// A song restarted to retune its radio: its start is not a new play (`trackListening`).
    @ObservationIgnored var retunedVideoId: String?
    /// The song last scrobbled (`ScrobbleRule`), and the callback with when it started.
    @ObservationIgnored var scrobbledVideoId: String?
    /// The speed songs play at (`PlayerController+Speed.swift`).
    var speed = PlaybackSpeed.current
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
        // touch delivery crashed with them on iOS 27 (architecture.md). The page has its own back.
        webView.allowsBackForwardNavigationGestures = false
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy

        proxy.onMessage = { [weak self] body in self?.handle(body) }
        proxy.onFinish = { [weak self] in
            self?.isLoading = false
            self?.loadError = nil
            if self?.videoShown == true { self?.applyVideoMode() }
            self?.onPageReady?()
        }
        proxy.onFail = { [weak self] error in
            self?.isLoading = false
            self?.loadError = error.localizedDescription
            self?.record("Page failed: \(error.localizedDescription)")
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
                videoLeftFront()
            } else {
                resumeAfterAway()
                awayAt = nil
                videoBackInFront()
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

    func reload() {
        isLoading = true
        loadError = nil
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

    func updateSettings(_ newValue: TestSettings) {
        guard newValue != settings else { return }
        let old = settings
        settings = newValue
        settings.save()
        if old.ownLockScreen != newValue.ownLockScreen { applyLockScreenSetting() }
        if old.keepAlive != newValue.keepAlive { tick() }
        if old.skipNonMusic != newValue.skipNonMusic { skipSettingChanged() }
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

    // MARK: Background: keep-alive and watchdog

    /// Every few seconds, and on scene changes: runs or stops the keep-alive loop, tracks the
    /// longest background stretch, and in the background acts on what the watchdog decides.
    func tick() {
        let now = Date()
        let fresh = lastStateAt.map { now.timeIntervalSince($0) <= BackgroundWatchdog.staleAfter } ?? false
        let sounding = fresh && (state.isPlaying || state.adShowing)

        // A saved song plays in the app's own player, which keeps the app running by itself.
        let shouldRun = KeepAlivePolicy.shouldRun(
            enabled: settings.keepAlive, isPlaying: sounding && !saved.isActive, lastPlayingAt: intent.lastPlayingAt, now: now)
        if shouldRun && !keepAlive.isRunning {
            if let problem = keepAlive.start() {
                counters.keepAliveFailures += 1
                record("Keep-alive did not start: \(problem)")
            } else {
                record("Keep-alive audio on")
            }
        } else if !shouldRun && keepAlive.isRunning {
            keepAlive.stop()
            record("Keep-alive audio off")
        }
        keepAliveRunning = keepAlive.isRunning

        backgroundRun.update(inBackground: isBackground, playing: sounding, now: now)
        if backgroundRun.longest > counters.longestBackgroundPlay + 1 {
            counters.longestBackgroundPlay = backgroundRun.longest
            counters.save()
        }

        // The watchdog looks after the page only; a saved song needs no pressing or reloading.
        guard isBackground, intent.wantsPlayback, !saved.isActive else {
            watchdog.reset()
            return
        }
        let snapshot = lastStateAt == nil ? nil : PlaybackSnapshot(isPlaying: state.isPlaying, adShowing: state.adShowing)
        switch watchdog.decide(now: now, lastStateAt: lastStateAt, snapshot: snapshot) {
        case .none:
            break
        case .ping:
            run("window.__musicApp && window.__musicApp.sendState && window.__musicApp.sendState()")
        case .nudgePlay:
            counters.watchdogNudges += 1
            counters.save()
            record("Music stopped in the background; pressing play")
            send(.play)
        case .reload:
            counters.pageUnresponsive += 1
            counters.save()
            restorePage(because: "the page stopped answering")
        }
    }

    /// Back in front: plays again when the page stopped as the app left and Akshat did not pause.
    private func resumeAfterAway() {
        guard !saved.isActive, AwayResume.shouldPlay(
            wantsPlayback: intent.wantsPlayback, isPlaying: state.isPlaying, adShowing: state.adShowing,
            hasSong: !state.title.isEmpty, stoppedAt: pageStoppedAt, awayAt: awayAt) else { return }
        counters.watchdogNudges += 1
        counters.save()
        record("Music stopped as the app left; playing again")
        send(.play)
    }

    /// Reopens the last song page at its position when music was wanted; otherwise reloads.
    func restorePage(because reason: String) {
        isLoading = true
        lastStateAt = nil
        if intent.wantsPlayback, let point = restorePoint {
            pendingRestore = point
            record("Reopening the last song (\(reason))")
            webView.load(URLRequest(url: point.url))
        } else {
            record("Reloading the page (\(reason))")
            webView.reload()
        }
    }

    // MARK: Commands

    func send(_ command: NowPlayingCenter.Command) {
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

    /// Shuffle and repeat: the page's own buttons.
    func command(_ name: String) {
        call(name)
    }

    /// Starts a song and moves to `position` once it plays (Resume after a restart).
    func play(videoId: String, playlistId: String?, startAt position: Double) {
        pendingSeek = position > 3 ? (videoId, position) : nil
        play(videoId: videoId, playlistId: playlistId)
    }

    /// Starts the song playing again with a tuning of its radio, back at the same place and
    /// without counting a second play.
    func retune(playlistId: String, params: String?) {
        guard let videoId = state.videoId else { return }
        retunedVideoId = videoId
        pendingSeek = state.position > 3 ? (videoId, state.position) : nil
        play(videoId: videoId, playlistId: playlistId, params: params)
    }

    /// Starts a song (with its list or radio) or a list in the page; a saved song playing stops.
    func play(videoId: String?, playlistId: String?, params: String? = nil) {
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
        if let params { target["params"] = params }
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
        let result = try await webView.callAsyncJavaScript(
            "return await window.__musicApp.request(endpoint, body)",
            arguments: ["endpoint": endpoint, "body": body], in: nil, contentWorld: .page)
        guard let text = result as? String else { throw PageError.noAnswer }
        return text
    }

    /// Where the song is now: the last reported position plus the time since, while playing.
    func position(at date: Date) -> Double {
        guard state.isPlaying, let lastStateAt else { return state.position }
        let moved = state.position + date.timeIntervalSince(lastStateAt) * speed
        return state.duration > 0 ? min(moved, state.duration) : moved
    }

    /// The message a page script error carries, or the error's own description.
    static func describe(_ error: Error) -> String {
        let info = (error as NSError).userInfo
        return info["WKJavaScriptExceptionMessage"] as? String ?? error.localizedDescription
    }

    enum PageError: LocalizedError {
        case noAnswer
        var errorDescription: String? { "The page did not answer" }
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
