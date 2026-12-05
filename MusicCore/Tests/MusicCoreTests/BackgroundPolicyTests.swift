import Foundation
import XCTest
@testable import MusicCore

final class BackgroundPolicyTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)
    private func at(_ seconds: TimeInterval) -> Date { start.addingTimeInterval(seconds) }

    func testIntentTurnsOnWhenPlayingAndOffOnlyOnExplicitPause() {
        var intent = PlaybackIntent()
        XCTAssertFalse(intent.wantsPlayback)
        intent.observed(isPlaying: false, now: at(0))
        XCTAssertFalse(intent.wantsPlayback)
        intent.observed(isPlaying: true, now: at(1))
        XCTAssertTrue(intent.wantsPlayback)
        XCTAssertEqual(intent.lastPlayingAt, at(1))
        intent.observed(isPlaying: false, now: at(2))
        XCTAssertTrue(intent.wantsPlayback, "a page pause alone is not Akshat's pause")
        intent.userPaused()
        XCTAssertFalse(intent.wantsPlayback)
        intent.userPlayed(now: at(3))
        XCTAssertTrue(intent.wantsPlayback)
    }

    func testKeepAliveRunsWhilePlayingAndForTheGracePeriod() {
        XCTAssertTrue(KeepAlivePolicy.shouldRun(enabled: true, isPlaying: true, lastPlayingAt: nil, now: at(0)))
        XCTAssertFalse(KeepAlivePolicy.shouldRun(enabled: false, isPlaying: true, lastPlayingAt: at(0), now: at(0)))
        XCTAssertFalse(KeepAlivePolicy.shouldRun(enabled: true, isPlaying: false, lastPlayingAt: nil, now: at(0)))
        XCTAssertTrue(KeepAlivePolicy.shouldRun(enabled: true, isPlaying: false, lastPlayingAt: at(0), now: at(599)))
        XCTAssertFalse(KeepAlivePolicy.shouldRun(enabled: true, isPlaying: false, lastPlayingAt: at(0), now: at(600)))
    }

    func testWatchdogLeavesPlayingAndAdsAlone() {
        var watchdog = BackgroundWatchdog()
        let playing = PlaybackSnapshot(isPlaying: true, adShowing: false)
        XCTAssertEqual(watchdog.decide(now: at(10), lastStateAt: at(5), snapshot: playing), .none)
        let ad = PlaybackSnapshot(isPlaying: false, adShowing: true)
        XCTAssertEqual(watchdog.decide(now: at(20), lastStateAt: at(19), snapshot: ad), .none)
    }

    func testWatchdogNudgesAPauseAfterSixSecondsAtMostThreeTimes() {
        var watchdog = BackgroundWatchdog()
        let paused = PlaybackSnapshot(isPlaying: false, adShowing: false)
        XCTAssertEqual(watchdog.decide(now: at(0), lastStateAt: at(0), snapshot: paused), .none)
        XCTAssertEqual(watchdog.decide(now: at(5), lastStateAt: at(5), snapshot: paused), .none)
        XCTAssertEqual(watchdog.decide(now: at(6), lastStateAt: at(6), snapshot: paused), .nudgePlay)
        XCTAssertEqual(watchdog.decide(now: at(12), lastStateAt: at(12), snapshot: paused), .nudgePlay)
        XCTAssertEqual(watchdog.decide(now: at(18), lastStateAt: at(18), snapshot: paused), .nudgePlay)
        XCTAssertEqual(watchdog.decide(now: at(24), lastStateAt: at(24), snapshot: paused), .none, "gives up after three")
        watchdog.stateReceived(PlaybackSnapshot(isPlaying: true, adShowing: false))
        XCTAssertEqual(watchdog.nudgesInARow, 0)
    }

    func testWatchdogPingsAQuietPageAndReloadsAfterThreeUnansweredPings() {
        var watchdog = BackgroundWatchdog()
        let playing = PlaybackSnapshot(isPlaying: true, adShowing: false)
        XCTAssertEqual(watchdog.decide(now: at(0), lastStateAt: nil, snapshot: nil), .ping)
        XCTAssertEqual(watchdog.decide(now: at(20), lastStateAt: at(0), snapshot: playing), .ping)
        XCTAssertEqual(watchdog.decide(now: at(25), lastStateAt: at(0), snapshot: playing), .ping)
        XCTAssertEqual(watchdog.decide(now: at(30), lastStateAt: at(0), snapshot: playing), .reload)
        XCTAssertEqual(watchdog.unansweredPings, 0)
        watchdog.stateReceived(playing)
        XCTAssertEqual(watchdog.decide(now: at(31), lastStateAt: at(31), snapshot: playing), .none)
    }

    func testBackgroundRunToleratesSongChangesButNotLongStops() {
        var run = BackgroundRun()
        run.update(inBackground: true, playing: true, now: at(0))
        run.update(inBackground: true, playing: true, now: at(100))
        run.update(inBackground: true, playing: false, now: at(110))
        run.update(inBackground: true, playing: true, now: at(112))
        XCTAssertEqual(run.longest, 112)
        run.update(inBackground: true, playing: false, now: at(140))
        run.update(inBackground: true, playing: true, now: at(150))
        run.update(inBackground: true, playing: true, now: at(160))
        XCTAssertEqual(run.longest, 112)
        XCTAssertEqual(run.startedAt, at(150))
        run.update(inBackground: false, playing: true, now: at(170))
        XCTAssertNil(run.startedAt)
    }

    func testRestorePointAcceptsOnlyYouTubeMusicSongPages() {
        let point = RestorePoint(pageURL: "https://music.youtube.com/watch?v=abcDEF12345&list=RDAMVM", position: 42.5)
        XCTAssertEqual(point?.position, 42.5)
        XCTAssertEqual(point?.url.host, "music.youtube.com")
        XCTAssertNil(RestorePoint(pageURL: "https://music.youtube.com/", position: 1))
        XCTAssertNil(RestorePoint(pageURL: "https://music.youtube.com/watch?list=x", position: 1))
        XCTAssertNil(RestorePoint(pageURL: "https://example.com/watch?v=abc", position: 1))
        XCTAssertNil(RestorePoint(pageURL: "http://music.youtube.com/watch?v=abc", position: 1))
        XCTAssertEqual(RestorePoint(pageURL: "https://music.youtube.com/watch?v=abc", position: -.infinity)?.position, 0)
    }

    func testSilentAudioIsAValidWAVOfZeros() {
        let data = SilentAudio.wav(seconds: 1, sampleRate: 22_050)
        XCTAssertEqual(data.count, 44 + 44_100)
        XCTAssertEqual(String(decoding: data.prefix(4), as: UTF8.self), "RIFF")
        XCTAssertEqual(String(decoding: data[8..<12], as: UTF8.self), "WAVE")
        XCTAssertEqual(String(decoding: data[36..<40], as: UTF8.self), "data")
        XCTAssertTrue(data.dropFirst(44).allSatisfy { $0 == 0 })
    }
}
