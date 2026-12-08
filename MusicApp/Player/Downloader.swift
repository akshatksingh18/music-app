import Foundation
import MusicCore
import Observation
import WebKit

/// Downloads the songs Akshat asks for (a song, an album, a playlist, liked songs), Spotify-style:
/// a hidden second YouTube Music page with the same sign-in plays each queued song muted and as
/// fast as the player allows (`download.js`), `offline.js` copies its audio, and `OfflineTest`
/// hands the whole song to `Downloads`. iOS stops muted page playback in the background, so it
/// runs while the app is open and online; the queue survives restarts.
@MainActor
@Observable
final class Downloader {
    private(set) var queue: [MediaItem]
    private(set) var current: MediaItem?
    /// How far the current song is, 0 to 1.
    private(set) var progress: Double = 0
    /// The speed the player accepted for the current song (16 is sixteen times real time).
    private(set) var speed: Double?
    private(set) var failed: [MediaItem] = []
    /// Why the queue is not moving (offline, in the background), if it is not.
    private(set) var waitingReason: String?

    let webView: WKWebView
    @ObservationIgnored let capture = OfflineTest(storageKey: "downloadTakes", folderName: "DownloadTakes")
    @ObservationIgnored var log: ((String) -> Void)?
    /// A song was downloaded (MusicService keeps its lyrics with it).
    @ObservationIgnored var onDownloaded: ((MediaItem) -> Void)?
    /// Online, in the foreground, with the page scripts ready: nil, or why not.
    @ObservationIgnored var blocker: () -> String? = { nil }
    /// The page scripts and request rules for the hidden page.
    @ObservationIgnored var scripts: () -> (sources: [String], rules: WKContentRuleList?) = { ([], nil) }

    @ObservationIgnored private let proxy = WebEventProxy()
    @ObservationIgnored private let downloads: Downloads
    @ObservationIgnored private var lastState = PlaybackState()
    @ObservationIgnored private var pageReady = false
    @ObservationIgnored private var scriptsInstalled = false
    @ObservationIgnored private var attempts: [String: Int] = [:]
    @ObservationIgnored private var startedAt = Date.distantPast
    @ObservationIgnored private var lastPosition: Double = 0
    @ObservationIgnored private var lastProgressAt = Date.distantPast
    @ObservationIgnored private var nudgedAt = Date.distantPast
    @ObservationIgnored private var timer: Timer?

    private static let key = "downloadQueue"
    static let maxAttempts = 2
    /// No progress this long and the song is tried again.
    static let stallLimit: TimeInterval = 45
    /// The hidden page sits in the window behind the main one at a real size: WebKit may pause
    /// muted video it considers invisible, and it cannot see views covering it.
    static let pageSize = CGSize(width: 320, height: 240)

    init(downloads: Downloads) {
        self.downloads = downloads
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([MediaItem].self, from: data) {
            queue = saved
        } else {
            queue = []
        }
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.applicationNameForUserAgent = PlayerController.safariSuffix
        configuration.websiteDataStore = .default()
        configuration.userContentController.add(proxy, contentWorld: .page, name: "musicApp")
        webView = WKWebView(frame: CGRect(x: 0, y: 0, width: Self.pageSize.width, height: Self.pageSize.height), configuration: configuration)
        webView.navigationDelegate = proxy
        webView.uiDelegate = proxy

        proxy.onMessage = { [weak self] body in self?.handle(body) }
        // Only YouTube Music counts as ready (the page is emptied to about:blank when idle).
        proxy.onFinish = { [weak self] in self?.pageReady = self?.webView.url?.host == "music.youtube.com" }
        proxy.onFail = { [weak self] error in
            self?.pageReady = false
            self?.retryCurrent(because: "the page did not load (\(error.localizedDescription))")
        }
        proxy.onCrash = { [weak self] in
            self?.pageReady = false
            self?.retryCurrent(because: "iOS ended the download page")
        }
        capture.log = { [weak self] text in self?.log?("Download: \(text)") }
        capture.isSaved = { [weak downloads] videoId in downloads?.contains(videoId) ?? false }
        capture.onWholeSong = { [weak self] take, file, duration in self?.keep(take, file: file, duration: duration) }
        capture.onChecked = { [weak self] take, kept in self?.checked(take, kept: kept) }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    var isActive: Bool { current != nil || !queue.isEmpty }

    func isQueued(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return current?.videoId == videoId || queue.contains { $0.videoId == videoId }
    }

    // MARK: Queue

    /// Queues the songs of `items` not downloaded yet; songs already kept from playing become
    /// downloads Akshat asked for.
    func enqueue(_ items: [MediaItem]) {
        for item in items where item.isTrack {
            if let videoId = item.videoId, downloads.contains(videoId) { downloads.markRequested(videoId) }
        }
        let waiting = Set(queue.compactMap(\.videoId) + [current?.videoId].compactMap { $0 })
        let new = downloads.library.missing(items, waiting: waiting)
        guard !new.isEmpty else { return }
        let ids = Set(new.compactMap(\.videoId))
        failed.removeAll { ids.contains($0.videoId ?? "") }
        for id in ids { attempts[id] = nil }
        queue += new
        save()
        log?("Downloads: \(new.count) song\(new.count == 1 ? "" : "s") queued")
        startNext()
    }

    func cancel(_ videoId: String) {
        if current?.videoId == videoId {
            stopCurrent()
            startNext()
        } else {
            queue.removeAll { $0.videoId == videoId }
            save()
        }
    }

    /// Cancels the songs of a list (the Download button of a list being downloaded).
    func cancel(_ items: [MediaItem]) {
        let ids = Set(items.compactMap(\.videoId))
        queue.removeAll { ids.contains($0.videoId ?? "") }
        save()
        if let id = current?.videoId, ids.contains(id) {
            stopCurrent()
            startNext()
        }
    }

    func cancelAll() {
        queue = []
        save()
        stopCurrent()
        unload()
        log?("Downloads: queue cancelled")
    }

    func retryFailed() {
        let items = failed
        failed = []
        enqueue(items)
    }

    /// The connection or the app's state changed: pause (the song goes back to the front of the
    /// queue) or carry on.
    func conditionsChanged() {
        if let reason = blocker() {
            waitingReason = isActive ? reason : nil
            if let item = current {
                stopCurrent()
                queue.insert(item, at: 0)
                save()
                log?("Downloads: paused (\(reason))")
            }
        } else {
            waitingReason = nil
            startNext()
        }
    }

    /// Starts the next song when nothing is downloading and it may run.
    func startNext() {
        guard current == nil else { return }
        guard !queue.isEmpty else {
            waitingReason = nil
            unload()
            return
        }
        if let reason = blocker() {
            waitingReason = reason
            return
        }
        waitingReason = nil
        let item = queue.removeFirst()
        save()
        guard let videoId = item.videoId else {
            startNext()
            return
        }
        current = item
        progress = 0
        speed = nil
        lastState = PlaybackState()
        lastPosition = 0
        startedAt = Date()
        lastProgressAt = startedAt
        nudgedAt = startedAt
        log?("Downloading \(item.title)")
        if pageReady {
            Task {
                _ = try? await webView.callAsyncJavaScript(
                    "window.__musicApp.stopDownload = false; return Boolean(window.__musicApp.play(target))",
                    arguments: ["target": ["videoId": videoId]], in: nil, contentWorld: .page)
            }
        } else {
            installScripts()
            webView.load(URLRequest(url: URL(string: "https://music.youtube.com/watch?v=\(videoId)")!))
        }
    }

    // MARK: The hidden page

    private func installScripts() {
        guard !scriptsInstalled else { return }
        let (sources, rules) = scripts()
        let controller = webView.configuration.userContentController
        if let rules { controller.add(rules) }
        for source in sources {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        }
        scriptsInstalled = !sources.isEmpty
    }

    private func handle(_ body: Any) {
        guard let message = body as? [String: Any], let type = message["type"] as? String else { return }
        switch type {
        case "state":
            let state = PlaybackState(message: message)
            lastState = state
            capture.observe(state)
            guard let current, state.videoId == current.videoId, state.duration > 0, !state.adShowing else { return }
            progress = min(1, max(0, state.position / state.duration))
            if state.position > lastPosition + 0.5 {
                lastPosition = state.position
                lastProgressAt = Date()
            }
        case "offline":
            capture.handle(message, state: lastState)
        case "event":
            if message["name"] as? String == "downloadRate", let rate = (message["detail"] as? NSNumber)?.doubleValue {
                speed = rate
                log?("Downloads: playing at \(rate)× speed")
            }
        case "log":
            log?("Download page: \(message["text"] as? String ?? "")")
        default:
            break
        }
    }

    /// Presses play when the song has not started, and tries again when it stopped moving.
    private func tick() {
        guard current != nil else { return }
        let now = Date()
        if now.timeIntervalSince(lastProgressAt) > Self.stallLimit {
            pageReady = false
            retryCurrent(because: "it stopped moving")
        } else if !lastState.isPlaying, now.timeIntervalSince(nudgedAt) > 8 {
            nudgedAt = now
            webView.evaluateJavaScript("window.__musicApp && window.__musicApp.command && window.__musicApp.command('play'); void 0", completionHandler: nil)
        }
    }

    // MARK: Results

    /// A whole song: kept as a download, with the queued item's names where the page gave none.
    private func keep(_ take: OfflineTake, file: URL, duration: Double) {
        var take = take
        let item = current?.videoId == take.videoId ? current : nil
        if let item {
            if take.title.isEmpty { take.title = item.title }
            if take.artist.isEmpty { take.artist = item.artist }
            if (take.album ?? "").isEmpty { take.album = item.album }
            if take.artworkURL == nil { take.artworkURL = item.thumbnail }
        }
        downloads.save(take: take, file: file, duration: duration, requested: true)
        guard downloads.contains(take.videoId) else { return }
        onDownloaded?(MediaItem(kind: .song, title: take.title, subtitle: take.artist, artist: take.artist,
                                album: take.album ?? "", thumbnail: take.artworkURL, videoId: take.videoId, duration: duration))
    }

    private func checked(_ take: OfflineTake, kept: Bool) {
        // Takes of songs the page moved on to, or from before this try, are not this download.
        guard let current, take.videoId == current.videoId, take.startedAt >= startedAt.addingTimeInterval(-1) else { return }
        if kept {
            attempts[take.videoId] = nil
            self.current = nil
            progress = 0
            startNext()
        } else {
            retryCurrent(because: take.verdict)
        }
    }

    private func retryCurrent(because reason: String) {
        guard let item = current, let videoId = item.videoId else { return }
        stopCurrent()
        let tries = (attempts[videoId] ?? 0) + 1
        attempts[videoId] = tries
        if tries < Self.maxAttempts {
            log?("Downloads: trying \(item.title) again (\(reason))")
            queue.insert(item, at: 0)
            save()
        } else {
            log?("Downloads: \(item.title) failed (\(reason))")
            failed.append(item)
        }
        startNext()
    }

    private func stopCurrent() {
        guard current != nil else { return }
        current = nil
        progress = 0
        speed = nil
        webView.evaluateJavaScript("if (window.__musicApp) { window.__musicApp.stopDownload = true; window.__musicApp.command && window.__musicApp.command('pause'); } void 0", completionHandler: nil)
    }

    /// Nothing to download: the hidden page is emptied to free its memory.
    private func unload() {
        guard let url = webView.url, url.absoluteString != "about:blank" else { return }
        pageReady = false
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    private func save() {
        if let data = try? JSONEncoder().encode(queue) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
