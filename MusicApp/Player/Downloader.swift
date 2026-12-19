import Foundation
import MusicCore
import Observation
import WebKit

/// Downloads the songs Akshat asks for (a song, an album, a playlist, liked songs), Spotify-style:
/// a hidden second YouTube Music page with the same sign-in plays each queued song muted and as
/// fast as the player allows (`download.js`). `wholefile.js` fetches the whole audio file from
/// the address the page asks for, in seconds; if it cannot, `offline.js` copies the audio as it
/// plays. `OfflineTest` hands the whole song to `Downloads`, whichever came first. The queue's
/// rules are `DownloadQueue` (MusicCore). iOS stops muted page playback in the background, so it
/// runs while the app is open and online; the queue, the song downloading first, survives restarts.
@MainActor
@Observable
final class Downloader {
    private(set) var state: DownloadQueue
    /// How far the current song is, 0 to 1.
    private(set) var progress: Double = 0
    /// The speed the player accepted for the current song (16 is sixteen times real time).
    private(set) var speed: Double?
    /// The current song's whole file is being fetched at once (not only played through).
    private(set) var fetchingWholeFile = false
    /// Why the queue is not moving (offline, in the background), if it is not.
    private(set) var waitingReason: String?

    let webView: WKWebView
    @ObservationIgnored let capture = OfflineTest(storageKey: "downloadTakes", folderName: "DownloadTakes")
    @ObservationIgnored var log: ((String) -> Void)?
    /// The saved queue could not be read at launch: never saved over until `readQueueAgain`.
    @ObservationIgnored private var queueUnread = false
    /// A song was downloaded (MusicService keeps its lyrics with it).
    @ObservationIgnored var onDownloaded: ((MediaItem) -> Void)?
    /// Online, in the foreground, with the page scripts ready: nil, or why not.
    @ObservationIgnored var blocker: () -> String? = { nil }
    /// The page scripts and request rules for the hidden page.
    @ObservationIgnored var scripts: () -> (sources: [String], rules: WKContentRuleList?) = { ([], nil) }
    /// Whether songs may be fetched as whole files (the Tests switch).
    @ObservationIgnored var wholeFileAllowed: () -> Bool = { true }
    /// The page said what became of the current song's whole file (fetching, or why not).
    @ObservationIgnored private var wholeFileNoted = false

    @ObservationIgnored private let proxy = WebEventProxy()
    @ObservationIgnored private let downloads: Downloads
    @ObservationIgnored private var lastState = PlaybackState()
    @ObservationIgnored private var pageReady = false
    @ObservationIgnored private var scriptsInstalled = false
    @ObservationIgnored private var startedAt = Date.distantPast
    @ObservationIgnored private var lastPosition: Double = 0
    @ObservationIgnored private var lastProgressAt = Date.distantPast
    @ObservationIgnored private var nudgedAt = Date.distantPast
    @ObservationIgnored private var timer: Timer?
    /// Page failures (load errors, iOS ending it) wait here instead of costing the song a try.
    @ObservationIgnored private var pageRecovery = PageRecovery()
    /// When the page may load again after a failure; `.distantFuture` waits for a change.
    @ObservationIgnored private var pageRetryAt: Date?

    private static let key = "downloadQueue"
    /// No progress this long and the song is tried again.
    static let stallLimit: TimeInterval = 45
    /// The hidden page sits in the window behind the main one at a real size: WebKit may pause
    /// muted video it considers invisible, and it cannot see views covering it.
    /// Phone-shaped: in a small window YouTube Music closes its player view.
    static let pageSize = CGSize(width: 320, height: 568)

    init(downloads: Downloads) {
        self.downloads = downloads
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LossyList<MediaItem>.self, from: $0).items }
        state = DownloadQueue(saved: saved ?? [])
        queueUnread = saved == nil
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
        proxy.onFinish = { [weak self] in
            guard let self else { return }
            pageReady = webView.url?.host == "music.youtube.com"
            if pageReady { pageRecovery.loaded() }
        }
        proxy.onFail = { [weak self] error in
            self?.pageFailed(crashed: false, because: "the page did not load (\(error.localizedDescription))")
        }
        proxy.onCrash = { [weak self] in
            self?.pageFailed(crashed: true, because: "iOS ended the download page")
        }
        capture.log = { [weak self] text in self?.log?("Download: \(text)") }
        capture.isSaved = { [weak downloads] videoId in downloads?.contains(videoId) ?? false }
        capture.onWholeSong = { [weak self] take, file, duration in self?.keep(take, file: file, duration: duration) }
        capture.onChecked = { [weak self] take, kept in self?.checked(take, kept: kept) }
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    /// The songs waiting (not the one downloading).
    var queue: [MediaItem] { state.waiting }
    var current: MediaItem? { state.current }
    var failed: [MediaItem] { state.failed }
    var isActive: Bool { state.isActive }

    func isQueued(_ videoId: String?) -> Bool { state.contains(videoId) }

    // MARK: Queue

    /// Queues the songs of `items` not downloaded yet; songs already kept from playing become
    /// downloads Akshat asked for.
    /// Queues the saved queue launch could not read (an early launch can read no settings).
    func readQueueAgain() {
        guard queueUnread else { return }
        queueUnread = false
        let saved = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LossyList<MediaItem>.self, from: $0).items }
        if let saved, !saved.isEmpty { enqueue(saved) } else { save() }
    }

    func enqueue(_ items: [MediaItem]) {
        for item in items where item.isTrack {
            if let videoId = item.videoId, downloads.contains(videoId) { downloads.markRequested(videoId) }
        }
        let new = state.add(downloads.library.missing(items, waiting: Set(state.saved.compactMap(\.videoId))))
        guard !new.isEmpty else { return }
        save()
        log?("Downloads: \(new.count) song\(new.count == 1 ? "" : "s") queued")
        pageTriedAgain()
        startNext()
    }

    func cancel(_ videoId: String) {
        cancel(ids: [videoId])
    }

    /// Cancels the songs of a list (the Download button of a list being downloaded).
    func cancel(_ items: [MediaItem]) {
        cancel(ids: Set(items.compactMap(\.videoId)))
    }

    private func cancel(ids: Set<String>) {
        let wasCurrent = state.cancel(ids)
        save()
        if wasCurrent {
            stopPage()
            startNext()
        }
    }

    func cancelAll() {
        let wasActive = state.current != nil
        state.cancelAll()
        save()
        if wasActive { stopPage() }
        waitingReason = nil
        unload()
        log?("Downloads: queue cancelled")
    }

    func retryFailed() {
        enqueue(state.takeFailed())
    }

    /// The connection or the app's state changed: pause (the song goes back to the front of the
    /// queue) or carry on; page failures start over.
    func conditionsChanged() {
        pageTriedAgain()
        if let reason = blocker() {
            waitingReason = isActive ? reason : nil
            if let item = state.pause() {
                stopPage()
                save()
                log?("Downloads: paused \(item.title) (\(reason))")
            }
        } else {
            waitingReason = nil
            startNext()
        }
    }

    /// Starts the next song when nothing is downloading and it may run.
    func startNext() {
        guard state.current == nil else { return }
        guard !state.waiting.isEmpty else {
            waitingReason = nil
            unload()
            return
        }
        if let reason = blocker() {
            waitingReason = reason
            return
        }
        if let pageRetryAt, pageRetryAt > Date() {
            waitingReason = pageRetryAt == .distantFuture ? "the download page keeps failing" : "the download page failed; trying again shortly"
            return
        }
        pageRetryAt = nil
        waitingReason = nil
        // Songs already on the phone (kept from playing, or a try that finished while it looked
        // stalled) are passed over.
        let (next, skipped) = state.start { [downloads] videoId in downloads.contains(videoId) }
        for videoId in skipped { downloads.markRequested(videoId) }
        save()
        guard let item = next, let videoId = item.videoId else {
            unload()
            return
        }
        progress = 0
        speed = nil
        fetchingWholeFile = false
        wholeFileNoted = false
        lastState = PlaybackState()
        lastPosition = 0
        startedAt = Date()
        lastProgressAt = startedAt
        nudgedAt = startedAt
        log?("Downloading \(item.title)")
        if pageReady {
            Task {
                _ = try? await webView.callAsyncJavaScript(
                    "window.__musicApp.stopDownload = false; window.__musicApp.wholeFile = whole; return Boolean(window.__musicApp.play(target))",
                    arguments: ["target": ["videoId": videoId], "whole": wholeFileAllowed()], in: nil, contentWorld: .page)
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
            let page = PlaybackState(message: message)
            lastState = page
            capture.observe(page)
            // An ad that plays is not a stall.
            if page.adShowing { lastProgressAt = Date() }
            guard let current, page.videoId == current.videoId, page.duration > 0, !page.adShowing else { return }
            // While the whole file comes, its bytes show the progress.
            if !fetchingWholeFile { progress = min(1, max(0, page.position / page.duration)) }
            if page.position > lastPosition + 0.5 {
                lastPosition = page.position
                lastProgressAt = Date()
            }
        case "offline":
            wholeFile(message)
            capture.handle(message, state: lastState)
        case "event":
            if message["name"] as? String == "downloadRate", let rate = (message["detail"] as? NSNumber)?.doubleValue {
                speed = rate
                log?("Downloads: playing at \(rate)× speed")
            }
            if message["name"] as? String == "downloadGaveUp", let detail = message["detail"] as? [String: Any] { gaveUp(detail) }
        case "log":
            log?("Download page: \(message["text"] as? String ?? "")")
        default:
            break
        }
    }

    /// The page's player dropped the song part way: tried again at once, on a fresh page. Not
    /// when the report is the last of the page before this try, or the whole file is coming.
    private func gaveUp(_ detail: [String: Any]) {
        guard let current, detail["videoId"] as? String == current.videoId, !fetchingWholeFile,
              Date().timeIntervalSince(startedAt) > 5 else { return }
        let position = (detail["position"] as? NSNumber)?.intValue ?? 0
        let duration = (detail["duration"] as? NSNumber)?.intValue ?? 0
        retryCurrent(because: "YouTube's player gave up at \(position) of \(duration) s")
    }

    /// Presses play when the song has not started, and tries again when it stopped moving.
    private func tick() {
        let now = Date()
        if current == nil, let pageRetryAt, pageRetryAt <= now {
            // Due once: cleared, so an empty or blocked queue is not started every tick.
            self.pageRetryAt = nil
            startNext()
            return
        }
        guard current != nil else { return }
        if now.timeIntervalSince(lastProgressAt) > Self.stallLimit {
            pageReady = false
            retryCurrent(because: "it stopped moving")
        } else if !lastState.isPlaying, now.timeIntervalSince(nudgedAt) > 8 {
            nudgedAt = now
            webView.evaluateJavaScript("window.__musicApp && window.__musicApp.command && window.__musicApp.command('play'); void 0", completionHandler: nil)
        }
    }

    /// The whole-file fetch of the current song: started, how far, or not used.
    private func wholeFile(_ message: [String: Any]) {
        guard let kind = message["kind"] as? String, kind.hasPrefix("wholeFile"),
              let current, message["videoId"] as? String == current.videoId else { return }
        switch kind {
        case "wholeFileStart":
            wholeFileNoted = true
            fetchingWholeFile = true
            progress = 0
        case "wholeFileProgress":
            if let fraction = (message["fraction"] as? NSNumber)?.doubleValue { progress = min(1, max(progress, fraction)) }
            lastProgressAt = Date()
        case "wholeFileFailed":
            wholeFileNoted = true
            fetchingWholeFile = false
        default:
            break
        }
    }

    // MARK: Results

    /// A whole song: kept as a download, with the queued item's names where the page gave none.
    private func keep(_ take: OfflineTake, file: URL, duration: Double) {
        var take = take
        if let item = current, item.videoId == take.videoId {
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
        guard let current, take.videoId == current.videoId else { return }
        if kept {
            if take.isWholeFile {
                log?("Downloads: \(current.title) fetched as a whole file in \(Int(Date().timeIntervalSince(startedAt))) s")
            } else if !wholeFileNoted, wholeFileAllowed() {
                log?("Downloads: the page's audio address was not seen, so \(current.title) played through")
            }
            // Whole and kept: done, even when the take began before a pause and resume.
            state.finish()
            save()
            progress = 0
            startNext()
        } else if take.isWholeFile {
            // The song keeps playing through; that copy is the fallback, so no try is lost.
            fetchingWholeFile = false
            log?("Downloads: the whole file of \(current.title) did not check out (\(take.playable == true ? "its length does not match the song" : "iOS cannot play it")); it plays through instead")
        } else if take.startedAt >= startedAt.addingTimeInterval(-1) {
            retryCurrent(because: take.verdict)
        }
        // A broken take from before this try (cut off by a pause) is not this try's result.
    }

    /// The page failed, not the song: the song goes back to the front without counting a try, and
    /// the page loads again after `PageRecovery`'s wait (none left: after the next change).
    private func pageFailed(crashed: Bool, because reason: String) {
        pageReady = false
        guard let item = state.pause() else { return }
        stopPage()
        save()
        let wait = pageRecovery.downloadPageFailed(crashed: crashed, online: blocker() == nil, at: Date())
        pageRetryAt = wait.map { Date().addingTimeInterval($0) } ?? .distantFuture
        log?("Downloads: \(item.title) waits; \(reason)" + (wait.map { ", loading again in \(Int($0)) s" } ?? ", waiting for a change"))
        startNext()
    }

    /// Something changed (the connection, the app's state, new songs): page failures start over.
    private func pageTriedAgain() {
        pageRecovery.triedAgain()
        pageRetryAt = nil
    }

    private func retryCurrent(because reason: String) {
        guard let item = current else { return }
        stopPage()
        switch state.failCurrent() {
        case .retrying: log?("Downloads: trying \(item.title) again (\(reason))")
        case .failed: log?("Downloads: \(item.title) failed (\(reason))")
        case nil: break
        }
        save()
        startNext()
    }

    /// Stops the hidden page's song (the queue already moved on) and drops what it had copied;
    /// the next song starts on a fresh page, since this one may be stuck.
    private func stopPage() {
        pageReady = false
        capture.abandon()
        progress = 0
        speed = nil
        fetchingWholeFile = false
        webView.evaluateJavaScript("if (window.__musicApp) { window.__musicApp.stopDownload = true; window.__musicApp.command && window.__musicApp.command('pause'); } void 0", completionHandler: nil)
    }

    /// Nothing to download: the hidden page is emptied to free its memory.
    private func unload() {
        guard let url = webView.url, url.absoluteString != "about:blank" else { return }
        pageReady = false
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    private func save() {
        // Never over a queue not read yet (`readQueueAgain` queues it with what came since).
        guard !queueUnread else { return }
        if let data = try? JSONEncoder().encode(state.saved) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
