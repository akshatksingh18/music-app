import Foundation
import MusicCore
import WebKit

/// The keep-alive loop and background watchdog: keeps music going while the app is away.
extension PlayerController {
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
    func resumeAfterAway() {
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
}
