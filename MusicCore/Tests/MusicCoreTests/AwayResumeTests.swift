import Foundation
import XCTest
@testable import MusicCore

/// Music stopped by leaving the app for a moment plays again on return.
final class AwayResumeTests: XCTestCase {
    private let away = Date(timeIntervalSince1970: 1_800_000_000)

    private func decide(wants: Bool = true, playing: Bool = false, ad: Bool = false, song: Bool = true,
                        stoppedAfter seconds: Double?) -> Bool {
        AwayResume.shouldPlay(wantsPlayback: wants, isPlaying: playing, adShowing: ad, hasSong: song,
                              stoppedAt: seconds.map { away.addingTimeInterval($0) }, awayAt: away)
    }

    func testAStopAsTheAppLeftPlaysAgain() {
        XCTAssertTrue(decide(stoppedAfter: 0.4), "WebKit paused just after leaving")
        XCTAssertTrue(decide(stoppedAfter: -1), "paused just before the scene change arrived")
        XCTAssertTrue(decide(stoppedAfter: 30), "paused while away")
    }

    func testHisOwnPausesAndOlderStopsStay() {
        XCTAssertFalse(decide(wants: false, stoppedAfter: 0.4), "he paused (lock screen, AirPods, a tap)")
        XCTAssertFalse(decide(stoppedAfter: -60), "stopped long before leaving")
        XCTAssertFalse(decide(stoppedAfter: nil))
        XCTAssertFalse(decide(playing: true, stoppedAfter: 0.4))
        XCTAssertFalse(decide(ad: true, stoppedAfter: 0.4))
        XCTAssertFalse(decide(song: false, stoppedAfter: 0.4))
        XCTAssertFalse(AwayResume.shouldPlay(wantsPlayback: true, isPlaying: false, adShowing: false, hasSong: true,
                                             stoppedAt: away, awayAt: nil))
    }
}
