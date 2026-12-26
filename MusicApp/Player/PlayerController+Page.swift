import Foundation
import MusicCore
import WebKit

/// The page: scripts and request rules installed before each load, and the messages its
/// scripts send (state, events, log lines, offline pieces).
extension PlayerController {
    /// Gives a page still opening a few seconds, so a screen opened early fills in by itself.
    func waitForPage() async throws {
        let check = """
            const api = window.__musicApp;
            if (!api || !api.request) return 0;
            const config = window.ytcfg;
            return config && config.get && config.get('INNERTUBE_CONTEXT') ? 2 : 1;
            """
        let deadline = Date(timeIntervalSinceNow: 5)
        while true {
            let answer = try? await webView.callAsyncJavaScript(check, arguments: [:], in: nil, contentWorld: .page)
            let stage = (answer as? NSNumber)?.intValue ?? 0
            if stage == 2 { return }
            if loadError != nil || Date() >= deadline {
                // With its scripts there, the page's own answer says what is wrong.
                if stage == 1 { return }
                throw loadError == nil ? PageError.loading : PageError.notOpen
            }
            try await Task.sleep(for: .milliseconds(250))
        }
    }

    // MARK: Page set-up

    func compileRules() async -> WKContentRuleList? {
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
    func installScripts() {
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
        if settings.keepPlayedSongs {
            if let source = Self.webFile("offline", ext: "js") { sources.append(source) } else { record("Script offline.js missing from the app") }
        }
        // A reload starts the page in the foreground state; tell it the real one.
        sources.append("window.__musicApp && window.__musicApp.setBackground(\(pageAway));")
        for source in sources {
            controller.addUserScript(WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
        }
    }

    /// The hidden download page's scripts: the main page's, always with ad removal, plus the
    /// audio copy (`offline.js`), the fast muted player (`download.js`), the SABR fetch
    /// (`sabrlib.js`, `sabrtest.js`) and the whole-file fetch (`wholefile.js`; each song also gets
    /// the Tests switch's current value). The SABR one comes first, so it keeps the page's own fetch.
    func downloaderScripts() -> (sources: [String], rules: WKContentRuleList?) {
        var sources = ["window.__musicAppConfig = { adRemoval: true, version: '\(Self.versionText)', downloader: true, wholeFile: \(settings.wholeFileDownloads) };"]
        for name in Self.scriptFiles + ["offline", "download", "sabrlib", "sabrtest", "wholefile"] {
            if let source = Self.webFile(name, ext: "js") {
                sources.append(source)
            } else {
                record("Script \(name).js missing from the app")
            }
        }
        sources.append("window.__musicApp && window.__musicApp.setBackground(false);")
        return (sources, rules)
    }

    /// The app's own page file, or a newer tested one kept from GitHub (`PageScripts`).
    private static func webFile(_ name: String, ext: String) -> String? {
        PageScripts.text("\(name).\(ext)")
    }

    /// In front: fetches newer tested page scripts if it is time (used from the next launch).
    func checkPageScripts() {
        guard settings.updatePageScripts else { return }
        Task {
            if let line = await PageScripts.checkForUpdate() { record(line) }
        }
    }

    /// Reloads the page iOS ended, unless it keeps ending (`PageRecovery`): then Try again.
    func pageCrashed() {
        guard pageRecovery.crashed(at: Date()) else {
            record("The page keeps closing; waiting for Try again")
            showLoadError("The page kept closing. Try again when you're ready.")
            return
        }
        counters.pageReloads += 1
        counters.save()
        restorePage(because: "iOS ended the page's process")
    }

    // MARK: Messages from the page

    func handle(_ body: Any) {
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

    /// A song of an album opened here shows the album's cover, as its page does, where YouTube
    /// Music sends a picture from its video.
    private func withAlbumCover(_ state: PlaybackState) -> PlaybackState {
        guard let videoId = state.videoId, let cover = albumCovers[videoId] else { return state }
        var state = state
        state.artworkURL = cover
        return state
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

    func updateState(_ reported: PlaybackState) {
        var new = withAlbumCover(reported)
        if new.repeatMode != repeatMode {
            sendRepeat()
            new.repeatMode = repeatMode
        }
        // The start page's own silent player can say it plays while there is no song at all.
        if new.title.isEmpty, new.videoId == nil {
            new.isPlaying = false
            new.position = 0
            new.duration = 0
        }
        // While a saved song plays, the paused page's reports are not the song playing. If the
        // page itself starts playing (after the pause has had time to land), it takes over.
        if saved.isActive {
            guard new.isPlaying, !new.adShowing, Date().timeIntervalSince(savedStartedAt) > 4 else { return }
            record("The page started playing; the saved song stops")
            stopSaved()
        }
        let now = Date()
        if !new.adShowing {
            new.settled = songChange.isSettled(videoId: new.videoId, names: new.title.isEmpty ? "" : new.trackKey, now: now)
            if !new.settled, !new.title.isEmpty { askAgainWhenSettled() }
        }
        let old = state
        state = new
        lastStateAt = now
        if old.isPlaying, !new.isPlaying { pageStoppedAt = now }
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
        // Only a settled report has an item, so the address and the names are the same song's.
        if let item = new.item, item.videoId != lastRecordedVideoId {
            lastRecordedVideoId = item.videoId
            if let videoId = item.videoId {
                downloads.played(videoId)
                loadSkips(for: videoId)
                applySpeed(of: videoId)
            }
            onTrackStarted?(item)
            // A long mix left part way carries on there (Resume's own place comes first).
            if settings.rememberLongPlaces, pendingSeek == nil, let videoId = item.videoId, let place = longPlaces.place(of: videoId) {
                pendingSeek = (videoId, place)
                record("Carrying on a long track at \(Int(place) / 60) min")
            }
        }
        if let pending = pendingSeek, new.item?.videoId == pending.videoId, new.duration > 0 {
            pendingSeek = nil
            send(.seek(pending.position))
            record("Resumed at \(Int(pending.position)) s")
        }
        trackListening(new, now: now)
        followPart()
        if settings.keepPlayedSongs { offline.observe(new) }
        nowPlaying.update(new)
    }

    /// A paused page reports nothing by itself: ask once more when `SongChange` stops waiting.
    private func askAgainWhenSettled() {
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(SongChange.patience + 0.2))
            guard !Task.isCancelled else { return }
            self?.run("window.__musicApp && window.__musicApp.sendState && window.__musicApp.sendState()")
        }
    }

    /// Counts a play once it passes `ListenRule` (again after a restart from the top, as with
    /// repeat one), and keeps where the song is for Resume after the app restarts.
    func trackListening(_ new: PlaybackState, now: Date) {
        guard let item = new.item, let videoId = item.videoId else { return }
        let restarted = new.position < 3
        if listenedVideoId == videoId, restarted { listenedVideoId = nil }
        if listenedVideoId != videoId, ListenRule.counts(position: new.position, duration: new.duration) {
            listenedVideoId = videoId
            onListened?(item)
        }
        if scrobbledVideoId == videoId, restarted { scrobbledVideoId = nil }
        if scrobbledVideoId != videoId, ScrobbleRule.counts(position: new.position, duration: new.duration) {
            scrobbledVideoId = videoId
            onScrobble?(item, now.addingTimeInterval(-new.position))
        }
        if now.timeIntervalSince(resumeSavedAt) >= 10 || !new.isPlaying || lastPoint?.item.videoId != videoId {
            resumeSavedAt = now
            let point = ResumePoint(item: item, playlistId: new.playlistId, position: new.position, at: now)
            lastPoint = point
            point.save()
            if settings.rememberLongPlaces, !new.adShowing,
               longPlaces.note(videoId: videoId, position: new.position, duration: new.duration, at: now) {
                if !longPlacesUnread { longPlaces.save() }
            }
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
}
