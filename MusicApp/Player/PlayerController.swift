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
    static let scriptFiles = ["core", "adprune", "background", "api", "bridge", "adskip"]
    static let adScriptFiles: Set<String> = ["adprune", "adskip"]
    static let tickInterval: TimeInterval = 5

    private(set) var state = PlaybackState()
    private(set) var counters: TestCounters
    private(set) var log: EventLog
    private(set) var isLoading = true
    private(set) var loadError: String?
    /// Whether iOS reports a working internet connection (Network framework; nothing is sent).
    private(set) var isOnline = true
    private(set) var settings: TestSettings
    private(set) var keepAliveRunning = false
    private(set) var isBackground = false
    private(set) var adTally = DailyAdTally.load()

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
    /// The offline test's saved songs (Settings → Tests and log).
    let offline = OfflineTest()

    @ObservationIgnored private let proxy: WebEventProxy
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()
    @ObservationIgnored private let keepAlive = KeepAlive()
    @ObservationIgnored private var rules: WKContentRuleList?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var intent = PlaybackIntent()
    @ObservationIgnored private var watchdog = BackgroundWatchdog()
    @ObservationIgnored private var backgroundRun: BackgroundRun
    @ObservationIgnored private(set) var lastStateAt: Date?
    @ObservationIgnored private var lastRecordedVideoId: String?
    @ObservationIgnored private var lastRecordedTrackKey: String?
    @ObservationIgnored private var restorePoint: RestorePoint?
    @ObservationIgnored private var pendingRestore: RestorePoint?
    @ObservationIgnored private var pendingSeek: (videoId: String, position: Double)?
    @ObservationIgnored private var listenedVideoId: String?
    @ObservationIgnored private var resumeSavedAt = Date.distantPast
    @ObservationIgnored private var crashRecorder: CrashRecorder?
    @ObservationIgnored private let pathMonitor = NWPathMonitor()

    init() {
        counters = TestCounters.load()
        log = EventLog.load()
        settings = TestSettings.load()
        backgroundRun = BackgroundRun(longest: TestCounters.load().longestBackgroundPlay)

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
        // Off: build 3 crashed inside UIKit's touch delivery on iOS 27 on the first tap, and
        // WebKit's swipe-back recognizers are the web view's extra gestures. The page has its own back.
        webView.allowsBackForwardNavigationGestures = false
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy

        proxy.onMessage = { [weak self] body in self?.handle(body) }
        proxy.onFinish = { [weak self] in
            self?.isLoading = false
            self?.loadError = nil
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
            Task { @MainActor in self?.connectionChanged(online: online) }
        }
        pathMonitor.start(queue: DispatchQueue(label: "music-app.connection"))
    }

    private func connectionChanged(online: Bool) {
        guard online != isOnline else { return }
        isOnline = online
        record(online ? "Back online" : "Offline")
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
        timer = Timer.scheduledTimer(withTimeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func sceneChanged(to phase: ScenePhase) {
        let background = phase == .background
        guard background != isBackground else { return }
        isBackground = background
        watchdog.reset()
        run("window.__musicApp && window.__musicApp.setBackground(\(background))")
        record(background ? "App in the background" : "App back in front")
        if !background { run("window.__musicApp && window.__musicApp.sendState && window.__musicApp.sendState()") }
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
        if old.offlineTest != newValue.offlineTest {
            installScripts()
            record("Offline test \(newValue.offlineTest ? "on" : "off"); page reloaded")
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
    private func tick() {
        let now = Date()
        let fresh = lastStateAt.map { now.timeIntervalSince($0) <= BackgroundWatchdog.staleAfter } ?? false
        let sounding = fresh && (state.isPlaying || state.adShowing)

        let shouldRun = KeepAlivePolicy.shouldRun(
            enabled: settings.keepAlive, isPlaying: sounding, lastPlayingAt: intent.lastPlayingAt, now: now)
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

        guard isBackground, intent.wantsPlayback else {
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

    /// Reopens the last song page at its position when music was wanted; otherwise reloads.
    private func restorePage(because reason: String) {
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

    /// Starts a song (with its list or radio) or a list in the page.
    func play(videoId: String?, playlistId: String?) {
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
        let result = try await webView.callAsyncJavaScript(
            "return await window.__musicApp.request(endpoint, body)",
            arguments: ["endpoint": endpoint, "body": body], in: nil, contentWorld: .page)
        guard let text = result as? String else { throw PageError.noAnswer }
        return text
    }

    /// Where the song is now: the last reported position plus the time since, while playing.
    func position(at date: Date) -> Double {
        guard state.isPlaying, let lastStateAt else { return state.position }
        let moved = state.position + date.timeIntervalSince(lastStateAt)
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

    private func call(_ name: String, value: Double = 0) {
        run("window.__musicApp && window.__musicApp.command && window.__musicApp.command('\(name)', \(value))")
    }

    private func run(_ script: String) {
        webView.evaluateJavaScript(script + "; void 0", completionHandler: nil)
    }

    // MARK: Page set-up

    private func compileRules() async -> WKContentRuleList? {
        guard let source = Self.webFile("blocklist", ext: "json") else {
            record("Blocklist missing from the app")
            return nil
        }
        do {
            let list: WKContentRuleList? = try await WKContentRuleListStore.default()
                .compileContentRuleList(forIdentifier: "music-app-blocklist", encodedContentRuleList: source)
            return list
        } catch {
            record("Blocklist failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Scripts and rules apply from the next page load.
    private func installScripts() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        controller.removeAllContentRuleLists()
        if settings.adRemoval, let rules { controller.add(rules) }

        var sources = ["window.__musicAppConfig = { adRemoval: \(settings.adRemoval), version: '\(Self.versionText)' };"]
        for name in Self.scriptFiles where settings.adRemoval || !Self.adScriptFiles.contains(name) {
            if let source = Self.webFile(name, ext: "js") {
                sources.append(source)
            } else {
                record("Script \(name).js missing from the app")
            }
        }
        if settings.offlineTest {
            if let source = Self.webFile("offline", ext: "js") { sources.append(source) } else { record("Script offline.js missing from the app") }
        }
        // A reload starts the page in the foreground state; tell it the real one.
        sources.append("window.__musicApp && window.__musicApp.setBackground(\(isBackground));")
        for source in sources {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        }
    }

    private static func webFile(_ name: String, ext: String) -> String? {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Web") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func pageCrashed() {
        counters.pageReloads += 1
        counters.save()
        restorePage(because: "iOS ended the page's process")
    }

    // MARK: Messages from the page

    private func handle(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "state":
            updateState(PlaybackState(message: message))
        case "event":
            handleEvent(message["name"] as? String ?? "", detail: message["detail"])
        case "log":
            record("Page: \(message["text"] as? String ?? "")")
        case "offline":
            offline.handle(message, state: state)
        default:
            break
        }
    }

    private func updateState(_ new: PlaybackState) {
        let now = Date()
        let old = state
        state = new
        lastStateAt = now
        intent.observed(isPlaying: new.isPlaying, now: now)
        watchdog.stateReceived(PlaybackSnapshot(isPlaying: new.isPlaying, adShowing: new.adShowing))
        if new.isPlaying, !new.adShowing, let point = RestorePoint(pageURL: new.pageURL, position: new.position) {
            restorePoint = point
        }
        if let pending = pendingRestore, new.duration > 0, !new.adShowing {
            pendingRestore = nil
            counters.restores += 1
            counters.save()
            record("Reopened at \(Int(pending.position)) s")
            if pending.position > 3 { send(.seek(pending.position)) }
            if !new.isPlaying { send(.play) }
        }
        if !new.adShowing, !new.title.isEmpty, new.trackKey != old.trackKey {
            counters.songsStarted += 1
            counters.save()
            record("Song \(counters.songsStarted): \(new.title) — \(new.artist)")
        }
        // Address and metadata change at slightly different moments: record once both have.
        if let item = new.item, item.videoId != lastRecordedVideoId, new.trackKey != lastRecordedTrackKey {
            lastRecordedVideoId = item.videoId
            lastRecordedTrackKey = new.trackKey
            onTrackStarted?(item)
        }
        if let pending = pendingSeek, new.videoId == pending.videoId, new.duration > 0, !new.adShowing {
            pendingSeek = nil
            send(.seek(pending.position))
            record("Resumed at \(Int(pending.position)) s")
        }
        trackListening(new, now: now)
        if settings.offlineTest { offline.observe(new) }
        nowPlaying.update(new)
    }

    /// Counts a play once it passes `ListenRule` (again after a restart from the top, as with
    /// repeat one), and keeps where the song is for Resume after the app restarts.
    private func trackListening(_ new: PlaybackState, now: Date) {
        guard let item = new.item, let videoId = item.videoId else { return }
        if listenedVideoId == videoId, new.position < 3 { listenedVideoId = nil }
        if listenedVideoId != videoId, ListenRule.counts(position: new.position, duration: new.duration) {
            listenedVideoId = videoId
            onListened?(item)
        }
        if now.timeIntervalSince(resumeSavedAt) >= 10 || !new.isPlaying {
            resumeSavedAt = now
            ResumePoint(item: item, playlistId: new.playlistId, position: new.position, at: now).save()
        }
    }

    private func handleEvent(_ name: String, detail: Any?) {
        let info = detail as? [String: Any]
        switch name {
        case "adDataRemoved":
            let count = (info?["count"] as? NSNumber)?.intValue ?? 1
            counters.adDataRemoved += count
            adTally.add(removed: count, on: Date())
            adTally.save()
            record("Removed \(count) ad entr\(count == 1 ? "y" : "ies") (\(info?["source"] as? String ?? "?"))")
        case "adDetected":
            counters.adsDetected += 1
            adTally.add(played: 1, on: Date())
            adTally.save()
            record("An ad started; muting it")
        case "adEnded":
            let how = info?["how"] as? String ?? "ran out"
            let seconds = (info?["seconds"] as? NSNumber)?.doubleValue ?? 0
            switch how {
            case "skip button": counters.adsSkippedByButton += 1
            case "seeked to end": counters.adsSeekedToEnd += 1
            default: counters.adsRanOut += 1
            }
            counters.adSecondsMuted += seconds
            record("Ad ended after \(String(format: "%.1f", seconds)) s (\(how))")
        case "backgroundResume":
            counters.backgroundResumes += 1
            record("Resumed a pause in the background")
        case "resumeFailed":
            counters.resumeFailures += 1
            record("Could not resume in the background: \(detail as? String ?? "?")")
        case "unmuteFix":
            counters.unmuteFixes += 1
            record("Undid a mute in the background")
        case "userPause":
            intent.userPaused()
            record("You paused")
        case "upNextStarted":
            let videoId = detail as? String ?? ""
            record("Playing your queued song \(videoId)")
            onUpNextStarted?(videoId)
        case "remoteAction":
            let action = detail as? String ?? "?"
            counters.webKitLockScreenCommands += 1
            if action == "pause" { intent.userPaused() }
            if action == "play" { intent.userPlayed(now: Date()) }
            record("Lock screen (WebKit): \(action)")
        default:
            record("Page event \(name)")
        }
        counters.save()
    }

    // MARK: Lock screen and audio session

    private func applyLockScreenSetting() {
        if settings.ownLockScreen {
            nowPlaying.enable { [weak self] command in self?.lockScreen(command) }
            nowPlaying.update(state)
        } else {
            nowPlaying.disable()
        }
    }

    private func lockScreen(_ command: NowPlayingCenter.Command) {
        counters.lockScreenCommands += 1
        counters.save()
        record("Lock screen: \(command.name)")
        control(command)
    }

    /// A press of the app's own play, pause, next, previous or scrubber: Akshat's pause stops the
    /// background layers from resuming, the same as a lock-screen pause.
    func control(_ command: NowPlayingCenter.Command) {
        if command == .previous, onPrevious?() == true { return }
        switch command {
        case .pause: intent.userPaused()
        case .play: intent.userPlayed(now: Date())
        case .toggle:
            if state.isPlaying { intent.userPaused() } else { intent.userPlayed(now: Date()) }
        default: break
        }
        send(command)
    }

    private func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // Mixable: the page's audio plays in WebKit's own process with its own session. Since
            // iOS 27 a non-mixable app session starting the silent keep-alive interrupts it, and
            // WebKit pauses the song about two seconds in (build 13 on the phone, 7 December).
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            record("Audio session: \(error.localizedDescription)")
        }
    }

    private func observeAudioSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue
            Task { @MainActor in self?.interruption(type: type, options: options) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
            Task { @MainActor in self?.routeChanged(reason: reason) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.record("Audio services reset; reactivating")
                self?.activateAudioSession()
                self?.tick()
            }
        })
    }

    private func interruption(type: UInt?, options: UInt?) {
        guard let type, let kind = AVAudioSession.InterruptionType(rawValue: type) else { return }
        switch kind {
        case .began:
            record("Audio interrupted (call, Siri or another app)")
        case .ended:
            let shouldResume = options.map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
            record("Interruption ended\(shouldResume ? "; resuming" : "; staying paused")")
            activateAudioSession()
            if shouldResume {
                intent.userPlayed(now: Date())
                send(.play)
            } else {
                intent.userPaused()
            }
            tick()
        @unknown default:
            break
        }
    }

    /// Headphones or a Bluetooth speaker gone: pause, as every music app does, rather than let
    /// the background resume carry on through the phone speaker.
    private func routeChanged(reason: UInt?) {
        guard let reason, AVAudioSession.RouteChangeReason(rawValue: reason) == .oldDeviceUnavailable else { return }
        intent.userPaused()
        send(.pause)
        record("Headphones or speaker disconnected; paused")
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
