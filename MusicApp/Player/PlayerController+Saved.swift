import Foundation
import MusicCore

/// Saved songs: playing a downloaded song from its file instead of the page. While one plays the
/// page is paused, the app's audio session stops mixing (so iOS shows this song on the lock
/// screen) and every command comes here; playing anything in the page ends it.
extension PlayerController {
    /// Whether songs can stream: online, the page loaded, and offline mode off.
    var canStream: Bool { isOnline && loadError == nil && !settings.offlineMode }

    func wireSaved() {
        saved.onState = { [weak self] state in self?.savedStateChanged(state) }
        saved.onEnded = { [weak self] in
            guard let self else { return }
            // Repeat one: `resume` starts a finished song again from its beginning.
            if savedRepeat == "one" { saved.resume() } else { onSavedNext?() }
        }
        saved.onFailed = { [weak self] reason in self?.savedFailed(reason) }
        downloads.log = { [weak self] text in self?.record(text) }
        downloads.playingId = { [weak self] in self?.state.videoId }
        offline.isSaved = { [weak self] videoId in self?.downloads.contains(videoId) ?? false }
        offline.onWholeSong = { [weak self] take, file, duration in
            self?.downloads.save(take: take, file: file, duration: duration, requested: false)
        }
        offline.handOverSaved()
    }

    func wireDownloader() {
        downloader.log = { [weak self] text in self?.record(text) }
        downloader.scripts = { [weak self] in self?.downloaderScripts() ?? ([], nil) }
        downloader.wholeFileAllowed = { [weak self] in self?.settings.wholeFileDownloads ?? true }
        downloader.blocker = { [weak self] in
            guard let self else { return "The app is closing" }
            if settings.offlineMode { return "Offline mode is on (turn off in Settings)" }
            if !isOnline { return "Waiting for a connection" }
            if onMobileData, !settings.downloadOnMobileData { return "Waiting for Wi-Fi (allow mobile data in Settings → Downloads & storage)" }
            if let free = Downloads.freeBytes, free < Downloads.minimumFreeBytes {
                return "Less than 1 GB free on the phone"
            }
            if isBackground { return "Open the app to carry on downloading" }
            if !startedUp { return "Starting" }
            return nil
        }
    }

    /// Plays a saved song from its file; false when it is not saved.
    @discardableResult
    func playSaved(_ videoId: String) -> Bool {
        guard let song = downloads.song(videoId) else { return false }
        if !saved.isActive {
            call("pause")
            // Repeat carries over from what played before.
            savedRepeat = state.repeatMode
        }
        // The page's background layers must not resume it underneath.
        intent.userPaused()
        applySpeed(of: videoId)
        saved.load(song, url: downloads.audioURL(of: song), artwork: downloads.artworkURL(of: song))
        savedStartedAt = Date()
        playsSavedFile = true
        activateAudioSession()
        nowPlaying.enable { [weak self] command in self?.lockScreen(command) }
        saved.resume()
        downloads.played(videoId)
        record("Playing \(song.title) from the phone")
        return true
    }

    /// Back to the page: the saved song stops, the session mixes again and the lock screen
    /// follows the setting.
    func stopSaved() {
        guard saved.isActive else { return }
        saved.stop()
        playsSavedFile = false
        activateAudioSession()
        applyLockScreenSetting()
    }

    /// The saved song's file would not play: on to the next, unless several in a row failed
    /// (`FailedPlays`), when playback stops rather than skip through the whole list.
    private func savedFailed(_ reason: String) {
        record("\(saved.song?.title ?? "A download") would not play from the phone (\(reason))")
        guard failedPlays.failed() else {
            record("Several downloads in a row would not play; stopped")
            saved.pause()
            return
        }
        onSavedNext?()
    }

    func sendSaved(_ command: NowPlayingCenter.Command) {
        switch command {
        case .play: saved.resume()
        case .pause: saved.pause()
        case .toggle: if saved.isPlaying { saved.pause() } else { saved.resume() }
        case .next: onSavedNext?()
        case .previous: saved.seek(to: 0)
        case .seek(let seconds): saved.seek(to: seconds)
        }
    }

    /// The saved song's state, handled as a page state would be: history, stats, Resume and
    /// the lock screen follow it.
    private func savedStateChanged(_ new: PlaybackState) {
        var new = new
        new.loggedIn = state.loggedIn
        new.repeatMode = savedRepeat
        let now = Date()
        let old = state
        state = new
        lastStateAt = now
        if !new.title.isEmpty, new.trackKey != old.trackKey {
            counters.songsStarted += 1
            counters.save()
        }
        if let item = new.item, item.videoId != lastRecordedVideoId {
            lastRecordedVideoId = item.videoId
            onTrackStarted?(item)
        }
        if new.isPlaying { failedPlays.playing(at: new.position) }
        if old.isPlaying, !new.isPlaying { savedStoppedAt = now }
        trackListening(new, now: now)
        nowPlaying.update(new)
        if new.repeatMode != old.repeatMode { onRepeatChanged?() }
    }
}
