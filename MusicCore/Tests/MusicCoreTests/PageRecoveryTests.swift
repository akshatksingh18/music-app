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
