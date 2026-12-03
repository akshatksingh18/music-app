import AVFoundation
import Observation
import SwiftUI
import WebKit

/// Owns the one web view running YouTube Music, the page scripts and request rules, the audio
/// session, the lock screen and the phase 0 test counters.
@MainActor
@Observable
final class PlayerController {
    static let homeURL = URL(string: "https://music.youtube.com/")!
    /// Appended to WebKit's user agent so it reads exactly like Safari's.
    static let safariSuffix = "Version/26.0 Mobile/15E148 Safari/604.1"
    static let scriptFiles = ["core", "adprune", "background", "bridge", "adskip"]
    static let adScriptFiles: Set<String> = ["adprune", "adskip"]

    private(set) var state = PlaybackState()
    private(set) var counters: TestCounters
    private(set) var log: EventLog
    private(set) var isLoading = true
    private(set) var loadError: String?
    private(set) var settings: TestSettings

    let webView: WKWebView

    @ObservationIgnored private let proxy: WebEventProxy
    @ObservationIgnored private let nowPlaying = NowPlayingCenter()
    @ObservationIgnored private var rules: WKContentRuleList?
    @ObservationIgnored private var isBackground = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        counters = TestCounters.load()
        log = EventLog.load()
        settings = TestSettings.load()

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
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy

        proxy.onMessage = { [weak self] body in self?.handle(body) }
        proxy.onFinish = { [weak self] in
            self?.isLoading = false
            self?.loadError = nil
        }
        proxy.onFail = { [weak self] error in
            self?.isLoading = false
            self?.loadError = error.localizedDescription
            self?.record("Page failed: \(error.localizedDescription)")
        }
        proxy.onCrash = { [weak self] in self?.pageCrashed() }

        observeAudioSession()
        Task { await start() }
    }

    // MARK: Lifecycle

    private func start() async {
        activateAudioSession()
        rules = await compileRules()
        applyLockScreenSetting()
        installScripts()
        record("Started \(Self.versionText)")
        webView.load(URLRequest(url: Self.homeURL))
    }

    func sceneChanged(to phase: ScenePhase) {
        let background = phase == .background
        guard background != isBackground else { return }
        isBackground = background
        run("window.__musicApp && window.__musicApp.setBackground(\(background))")
        record(background ? "App in the background" : "App back in front")
        if !background { run("window.__musicApp && window.__musicApp.sendState && window.__musicApp.sendState()") }
    }

    func reload() {
        isLoading = true
        webView.reload()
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
        if old.adRemoval != newValue.adRemoval {
            installScripts()
            record("Ad removal \(newValue.adRemoval ? "on" : "off"); page reloaded")
            reload()
        }
    }

    func resetTests() {
        counters = TestCounters()
        counters.save()
        log.clear()
        record("Counters and log cleared")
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
        record("Page process ended; reloading")
        reload()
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
        default:
            break
        }
    }

    private func updateState(_ new: PlaybackState) {
        let old = state
        state = new
        if !new.adShowing, !new.title.isEmpty, new.trackKey != old.trackKey {
            counters.songsStarted += 1
            counters.save()
            record("Song \(counters.songsStarted): \(new.title) — \(new.artist)")
        }
        nowPlaying.update(new)
    }

    private func handleEvent(_ name: String, detail: Any?) {
        let info = detail as? [String: Any]
        switch name {
        case "adDataRemoved":
            let count = (info?["count"] as? NSNumber)?.intValue ?? 1
            counters.adDataRemoved += count
            record("Removed \(count) ad entr\(count == 1 ? "y" : "ies") (\(info?["source"] as? String ?? "?"))")
        case "adDetected":
            counters.adsDetected += 1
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
        send(command)
    }

    private func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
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
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.record("Audio services reset; reactivating")
                self?.activateAudioSession()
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
            record("Interruption ended\(shouldResume ? "; resuming" : "")")
            activateAudioSession()
            if shouldResume { send(.play) }
        @unknown default:
            break
        }
    }

    // MARK: Log

    private func record(_ text: String) {
        log.add(text)
    }

    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
