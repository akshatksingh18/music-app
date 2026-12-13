import MusicCore
import XCTest

/// A download that will not play goes on to the next, but a run of them stops.
final class FailedPlaysTests: XCTestCase {
    func testARunOfFailuresStops() {
        var plays = FailedPlays()
        for _ in 1..<FailedPlays.limit { XCTAssertTrue(plays.failed()) }
        XCTAssertFalse(plays.failed())
        XCTAssertTrue(plays.failed(), "after stopping, the next song gets a fresh count")
    }

    func testASongThatPlaysEndsTheRun() {
        var plays = FailedPlays()
        XCTAssertTrue(plays.failed())
        XCTAssertTrue(plays.failed())
        plays.playing(at: 1)
        XCTAssertEqual(plays.inARow, 2)
        plays.playing(at: 6)
        XCTAssertEqual(plays.inARow, 0)
        for _ in 1..<FailedPlays.limit { XCTAssertTrue(plays.failed()) }
    }
}
