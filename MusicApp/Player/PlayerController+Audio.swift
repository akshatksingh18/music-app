import AVFoundation
import MusicCore
import Foundation

/// The lock screen and the audio session: interruptions, route changes and services resets.
extension PlayerController {
    // MARK: Lock screen and audio session

    func applyLockScreenSetting() {
        if settings.ownLockScreen {
            nowPlaying.enable { [weak self] command in self?.lockScreen(command) }
            nowPlaying.update(state)
        } else {
            nowPlaying.disable()
        }
    }

    func lockScreen(_ command: NowPlayingCenter.Command) {
        counters.lockScreenCommands += 1
        counters.save()
        record("Lock screen: \(command.name)")
        control(command)
    }

    /// A press of the app's own play, pause, next, previous or scrubber: Akshat's pause stops the
    /// background layers from resuming, the same as a lock-screen pause.
    func control(_ command: NowPlayingCenter.Command) {
        if command == .previous, onPrevious?() == true { return }
        if command == .play || command == .toggle, !saved.isActive, onPlay?() == true { return }
        // A saved song's presses are its own; they must not ask the page's layers to resume.
        if saved.isActive {
            if [.play, .pause, .toggle].contains(command) { userActed() }
            send(command)
            return
        }
        switch command {
        case .pause:
            intent.userPaused()
            userActed()
        case .play:
            intent.userPlayed(now: Date())
            userActed()
        case .toggle:
            if state.isPlaying { intent.userPaused() } else { intent.userPlayed(now: Date()) }
            userActed()
        default: break
        }
        send(command)
    }

    /// Akshat's own play or pause outranks resuming after a disconnect or an interruption.
    private func userActed() {
        reconnect.userActed()
        interrupted.userActed()
    }

    func activateAudioSession() {
        do {
            let session = AVAudioSession.sharedInstance()
            // Mixable: the page's audio plays in WebKit's own process with its own session, and a
            // non-mixable app session starting the silent keep-alive interrupts it (WebKit then
            // pauses the song about two seconds in). A saved song plays in the app's own player
            // with the page paused: not mixing makes iOS show it on the lock screen.
            try session.setCategory(.playback, mode: .default, options: saved.isActive ? [] : [.mixWithOthers])
            // A call's banner no longer cuts the music off; answering it still does. Lowering the
            // music for a notification's sound is iOS's own, with no way out for an app.
            try? session.setPrefersNoInterruptionsFromSystemAlerts(true)
            try session.setActive(true)
        } catch {
            record("Audio session: \(error.localizedDescription)")
        }
    }

    func observeAudioSession() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let type = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
            let options = (note.userInfo?[AVAudioSessionInterruptionOptionKey] as? NSNumber)?.uintValue
            let reason = (note.userInfo?[AVAudioSessionInterruptionReasonKey] as? NSNumber)?.uintValue
            Task { @MainActor in self?.interruption(type: type, options: options, reason: reason) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? NSNumber)?.uintValue
            Task { @MainActor in self?.routeChanged(reason: reason) }
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.audioServicesReset() }
        })
    }

    /// iOS restarted its audio services (rare): every audio player made before no longer plays,
    /// so the silent loop and a saved song are made again (Apple's advice for this notice).
    private func audioServicesReset() {
        record("Audio services reset; rebuilding the players")
        activateAudioSession()
        keepAlive.discard()
        saved.rebuild()
        tick()
    }

    private func interruption(type: UInt?, options: UInt?, reason: UInt?) {
        guard let type, let kind = AVAudioSession.InterruptionType(rawValue: type) else { return }
        switch kind {
        case .began:
            let suspended = reason.flatMap(AVAudioSession.InterruptionReason.init(rawValue:)) == .appWasSuspended
            // The page's own pause may be reported first: what Akshat wants playing counts.
            let playing = saved.isActive
                ? InterruptionResume.wasPlaying(isPlaying: state.isPlaying, stoppedAt: savedStoppedAt, now: Date())
                : state.isPlaying || intent.wantsPlayback
            interrupted.began(wasPlaying: playing, appWasSuspended: suspended)
            record("Audio interrupted (call, Siri or another app)\(suspended ? " while suspended" : "")")
        case .ended:
            let allowed = options.map { AVAudioSession.InterruptionOptions(rawValue: $0).contains(.shouldResume) } ?? false
            // Only what was playing resumes: never a song paused before the call.
            let shouldResume = interrupted.ended(shouldResume: allowed)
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
    /// the background resume carry on through the phone speaker. Headphones, Bluetooth or the
    /// car back soon after: play again (`ReconnectResume`).
    private func routeChanged(reason: UInt?) {
        guard let reason, let change = AVAudioSession.RouteChangeReason(rawValue: reason) else { return }
        switch change {
        case .oldDeviceUnavailable:
            reconnect.disconnected(wasPlaying: state.isPlaying, now: Date())
            intent.userPaused()
            send(.pause)
            record("Headphones or speaker disconnected; paused")
        case .newDeviceAvailable:
            let port = AVAudioSession.sharedInstance().currentRoute.outputs.first?.portType.rawValue ?? ""
            guard reconnect.connected(portType: port, enabled: settings.resumeOnReconnect, now: Date()) else { return }
            record("Headphones or car reconnected; resuming")
            activateAudioSession()
            intent.userPlayed(now: Date())
            send(.play)
            tick()
        default:
            break
        }
    }
}
