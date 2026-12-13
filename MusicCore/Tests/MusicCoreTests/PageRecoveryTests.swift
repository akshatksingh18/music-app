import MusicCore
import XCTest

/// A page that fails to load while online is tried again a few times, then left for Try again.
final class PageRecoveryTests: XCTestCase {
    func testFailedLoadsWaitLongerThenStop() {
        var recovery = PageRecovery()
        XCTAssertEqual(recovery.loadFailed(online: true), 5)
        XCTAssertEqual(recovery.loadFailed(online: true), 30)
        XCTAssertEqual(recovery.loadFailed(online: true), 120)
        XCTAssertNil(recovery.loadFailed(online: true))
        recovery.loaded()
        XCTAssertEqual(recovery.loadFailed(online: true), 5)
        // Try again after the retries ran out gives the next failure its retries back.
        _ = recovery.loadFailed(online: true)
        _ = recovery.loadFailed(online: true)
        XCTAssertNil(recovery.loadFailed(online: true))
        recovery.triedAgain()
        XCTAssertEqual(recovery.loadFailed(online: true), 5)
    }

    func testAnOfflineFailureWaitsForTheConnection() {
        var recovery = PageRecovery()
        XCTAssertNil(recovery.loadFailed(online: false))
        XCTAssertEqual(recovery.failedLoads, 0)
        XCTAssertEqual(recovery.loadFailed(online: true), 5)
    }

    func testACrashingPageReloadsThreeTimesInFiveMinutes() {
        var recovery = PageRecovery()
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(recovery.crashed(at: start))
        XCTAssertTrue(recovery.crashed(at: start.addingTimeInterval(60)))
        XCTAssertTrue(recovery.crashed(at: start.addingTimeInterval(120)))
        XCTAssertFalse(recovery.crashed(at: start.addingTimeInterval(180)))
        // Five minutes after the first crash, one more reload is allowed.
        XCTAssertTrue(recovery.crashed(at: start.addingTimeInterval(300)))
        XCTAssertFalse(recovery.crashed(at: start.addingTimeInterval(310)))
    }

    func testTheDownloadPageWaitsThenWaitsForAChange() {
        var recovery = PageRecovery()
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(recovery.downloadPageFailed(crashed: false, online: true, at: start), 5)
        XCTAssertEqual(recovery.downloadPageFailed(crashed: false, online: true, at: start), 30)
        XCTAssertEqual(recovery.downloadPageFailed(crashed: false, online: true, at: start), 120)
        XCTAssertNil(recovery.downloadPageFailed(crashed: false, online: true, at: start))
        XCTAssertNil(recovery.downloadPageFailed(crashed: false, online: false, at: start))
        // A crash loads again at once, three times in five minutes.
        for second in 0..<3 { XCTAssertEqual(recovery.downloadPageFailed(crashed: true, online: true, at: start.addingTimeInterval(Double(second))), 0) }
        XCTAssertNil(recovery.downloadPageFailed(crashed: true, online: true, at: start.addingTimeInterval(4)))
        recovery.triedAgain()
        XCTAssertEqual(recovery.downloadPageFailed(crashed: true, online: true, at: start.addingTimeInterval(5)), 0)
        XCTAssertEqual(recovery.downloadPageFailed(crashed: false, online: true, at: start), 5)
    }

    func testAPageFailureCostsTheSongNoTry() {
        let song = MediaItem(kind: .song, title: "A", videoId: "a")
        var queue = DownloadQueue()
        queue.add([song])
        _ = queue.start { _ in false }
        queue.pause()
        _ = queue.start { _ in false }
        XCTAssertEqual(queue.failCurrent(), .retrying)
        _ = queue.start { _ in false }
        queue.pause()
        _ = queue.start { _ in false }
        XCTAssertEqual(queue.failCurrent(), .failed)
    }

    func testTryAgainAndSpacedCrashesStartOver() {
        var recovery = PageRecovery()
        let start = Date(timeIntervalSince1970: 1_000_000)
        for minute in 0..<3 { XCTAssertTrue(recovery.crashed(at: start.addingTimeInterval(Double(minute) * 60))) }
        XCTAssertFalse(recovery.crashed(at: start.addingTimeInterval(200)))
        recovery.triedAgain()
        XCTAssertTrue(recovery.crashed(at: start.addingTimeInterval(210)))
        // A crash every ten minutes always reloads.
        var spaced = PageRecovery()
        for step in 0..<6 { XCTAssertTrue(spaced.crashed(at: start.addingTimeInterval(Double(step) * 600))) }
        // Loading normally does not forget recent crashes: a page that loads and then closes again is the loop.
        recovery.loaded()
        XCTAssertEqual(recovery.recentCrashes.count, 1)
    }
}
