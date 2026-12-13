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
    }

    func testAnOfflineFailureWaitsForTheConnection() {
        var recovery = PageRecovery()
        XCTAssertNil(recovery.loadFailed(online: false))
        XCTAssertEqual(recovery.failedLoads, 0)
        XCTAssertEqual(recovery.loadFailed(online: true), 5)
    }
}
