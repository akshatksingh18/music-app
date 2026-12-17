import MusicCore
import SwiftUI

/// The four phase 0 checks with their counters, the comparison switches and the on-phone log.
/// Opened from Settings → Tests and log.
struct TestPanel: View {
    let player: PlayerController

    var body: some View {
        Form {
            nowPlaying
            adsSection
            backgroundSection
            lockScreenSection
            signInSection
            optionsSection
            offlineSection
            pageSection
            logSection
        }
        .navigationTitle("Tests")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var counters: TestCounters { player.counters }

    private func minutes(_ seconds: Double) -> String {
        seconds < 60 ? "\(Int(seconds)) s" : "\(Int(seconds / 60)) min"
    }

    private var nowPlaying: some View {
        Section("Now playing") {
            if player.state.title.isEmpty {
                Text("Nothing yet. Play a song on the page.")
                    .foregroundStyle(.secondary)
            } else {
                LabeledContent("Song", value: player.state.title)
                LabeledContent("Artist", value: player.state.artist)
                LabeledContent("State", value: player.state.adShowing ? "Ad showing, muted" : (player.state.isPlaying ? "Playing" : "Paused"))
            }
        }
    }

    private var adsSection: some View {
        Section {
            LabeledContent("Songs started", value: "\(counters.songsStarted)")
            LabeledContent("Ad entries removed", value: "\(counters.adDataRemoved)")
            LabeledContent("Ads that still started", value: "\(counters.adsDetected)")
            LabeledContent("Ended by skip button", value: "\(counters.adsSkippedByButton)")
            LabeledContent("Ended by jumping to the end", value: "\(counters.adsSeekedToEnd)")
            LabeledContent("Ran out (muted)", value: "\(counters.adsRanOut)")
            LabeledContent("Seconds of ads muted", value: String(format: "%.0f", counters.adSecondsMuted))
        } header: {
            Text("1. No ads")
        } footer: {
            Text("Play about 30 songs. Passing: Ads that still started stays at 0, or each one ended muted within a few seconds.")
        }
    }

    private var backgroundSection: some View {
        Section {
            LabeledContent("Longest unbroken background play", value: minutes(counters.longestBackgroundPlay))
            LabeledContent("Keep-alive audio", value: player.keepAliveRunning ? "Running" : "Off")
            LabeledContent("Page pauses resumed", value: "\(counters.backgroundResumes)")
            LabeledContent("Resumes that failed", value: "\(counters.resumeFailures)")
            LabeledContent("Mutes undone", value: "\(counters.unmuteFixes)")
            LabeledContent("Watchdog play presses", value: "\(counters.watchdogNudges)")
            LabeledContent("Page stopped answering", value: "\(counters.pageUnresponsive)")
            LabeledContent("Page ended by iOS", value: "\(counters.pageReloads)")
            LabeledContent("Reopened at the last song", value: "\(counters.restores)")
            if counters.keepAliveFailures > 0 {
                LabeledContent("Keep-alive failures", value: "\(counters.keepAliveFailures)")
            }
        } header: {
            Text("2. Plays while locked")
        } footer: {
            Text("Start a playlist, lock the phone for 30 minutes or more, and switch to other apps. Passing: the longest unbroken play passes 30 minutes and the music never stops on its own. Also unplug headphones once: it should pause.")
        }
    }

    private var lockScreenSection: some View {
        Section {
            LabeledContent("Presses through the app", value: "\(counters.lockScreenCommands)")
            LabeledContent("Presses through WebKit", value: "\(counters.webKitLockScreenCommands)")
        } header: {
            Text("3. Lock-screen buttons")
        } footer: {
            Text("Try play/pause, next, previous and scrubbing from the lock screen and Control Center. Passing: each works once (next skips one song, not two) and the artwork shows.")
        }
    }

    private var signInSection: some View {
        Section {
            Text("Sign in with the spare Google account from the page's profile button, close the app fully, and reopen it.")
        } header: {
            Text("4. Sign-in")
        } footer: {
            Text("Passing: still signed in after reopening. Never use your main account here.")
        }
    }

    private var optionsSection: some View {
        Section {
            Toggle("Ad removal", isOn: Binding(
                get: { player.settings.adRemoval },
                set: { value in
                    var settings = player.settings
                    settings.adRemoval = value
                    player.updateSettings(settings)
                }
            ))
            Toggle("App's own lock-screen controls", isOn: Binding(
                get: { player.settings.ownLockScreen },
                set: { value in
                    var settings = player.settings
                    settings.ownLockScreen = value
                    player.updateSettings(settings)
                }
            ))
            Toggle("Silent keep-alive audio", isOn: Binding(
                get: { player.settings.keepAlive },
                set: { value in
                    var settings = player.settings
                    settings.keepAlive = value
                    player.updateSettings(settings)
                }
            ))
            Toggle(isOn: Binding(
                get: { player.settings.updatePageScripts },
                set: { value in
                    var settings = player.settings
                    settings.updatePageScripts = value
                    player.updateSettings(settings)
                }
            )) {
                Text("Update page scripts")
                Text(PageScripts.summary)
            }
        } header: {
            Text("Compare")
        } footer: {
            Text("Ad removal off shows what YouTube normally plays; changing it reloads the page. Lock-screen off leaves the controls to WebKit. Keep-alive off shows whether background play holds without it. Page scripts come from the app or, once CI has passed newer ones, your GitHub (checked by hash, used from the next launch); off goes back to the app's own.")
        }
    }

    private var offline: OfflineTest { player.offline }

    private var offlineSection: some View {
        Section {
            Toggle("Save played songs", isOn: Binding(
                get: { player.settings.keepPlayedSongs },
                set: { value in
                    var settings = player.settings
                    settings.keepPlayedSongs = value
                    player.updateSettings(settings)
                }
            ))
            Toggle("Fetch whole files for downloads", isOn: Binding(
                get: { player.settings.wholeFileDownloads },
                set: { value in
                    var settings = player.settings
                    settings.wholeFileDownloads = value
                    player.updateSettings(settings)
                }
            ))
            if let source = offline.pageSource {
                LabeledContent("Page plays through", value: source)
            }
            ForEach(offline.takes) { take in
                VStack(alignment: .leading, spacing: 4) {
                    Text(take.title.isEmpty ? take.videoId : take.title).font(.headline)
                    Text("\(take.verdict) · \(take.container == .webm ? "webm → caf" : take.container.rawValue) · \(take.bytes / 1024) KB · \(take.chunks) pieces")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(fileLine(take)).font(.caption).foregroundStyle(.secondary)
                    if take.playable == true, take.keptInDownloads != true {
                        Button(offline.playingId == take.id ? "Stop" : "Play saved file") {
                            if offline.playingId == take.id {
                                offline.stop()
                            } else {
                                player.control(.pause)
                                offline.play(take)
                            }
                        }
                    }
                }
            }
            if !offline.takes.isEmpty {
                Button("Delete saved test songs (\(offline.totalBytes / 1_048_576) MB)", role: .destructive) { offline.deleteAll() }
            }
        } header: {
            Text("Offline test")
        } footer: {
            Text("On: songs you play are copied from what the page already received into files on this phone (the newest \(OfflineTest.keep)). Play one to the end without jumping, then try Play saved file in airplane mode. Turning this on or off reloads the page. Fetch whole files: downloads take each song's whole audio file from the address the page asks for, in seconds; off (or when that fails), songs play through at up to 16×; from the next song.")
        }
    }

    private func fileLine(_ take: OfflineTake) -> String {
        if take.keptInDownloads == true { return "Plays in iOS; kept in Downloads" }
        switch take.playable {
        case .none: return take.finished ? "Checking the file…" : "Song still playing"
        case .some(false): return "iOS cannot play this file"
        case .some(true): return "Plays in iOS, \(Int(take.fileDuration ?? 0)) of \(Int(take.duration)) s"
        }
    }

    private var pageSection: some View {
        Section("Page") {
            Button("Reload page") { player.reload() }
            Button("Go to YouTube Music home") { player.goHome() }
            Button("Clear counters and log", role: .destructive) { player.resetTests() }
            LabeledContent("Version", value: PlayerController.versionText)
        }
    }

    private var logSection: some View {
        Section {
            if player.log.lines.isEmpty {
                Text("Empty").foregroundStyle(.secondary)
            } else {
                ForEach(Array(player.log.lines.reversed().enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }
            }
        } header: {
            Text("Log, newest first")
        } footer: {
            Text("Kept only on this phone.")
        }
    }
}
