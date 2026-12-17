import Foundation
import XCTest
@testable import MusicCore

final class SeekHoldTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    func testTheBarHoldsTheNewPlaceUntilThePlayerReportsIt() {
        let hold = SeekHold(videoId: "a", target: 60, at: start)
        let soon = start.addingTimeInterval(0.5)
        XCTAssertEqual(hold.position(reported: 12.5, videoId: "a", playing: true, speed: 1, at: soon), 60.5,
                       "the old place, still reported, is not shown")
        XCTAssertEqual(hold.position(reported: 60.9, videoId: "a", playing: true, speed: 1, at: soon), 60.9,
                       "once reported near it, the player's own place")
        XCTAssertEqual(hold.position(reported: 12, videoId: "a", playing: false, speed: 1, at: soon), 60, "paused: stays put")
        XCTAssertEqual(hold.position(reported: 12, videoId: "a", playing: true, speed: 2, at: soon), 61, "moves on at the speed")
    }

    func testTheHoldEndsAfterItsWindowOrOnAnotherSong() {
        let hold = SeekHold(videoId: "a", target: 60, at: start)
        XCTAssertEqual(hold.position(reported: 12, videoId: "a", playing: true, speed: 1,
                                     at: start.addingTimeInterval(SeekHold.window)), 12, "a seek that never landed shows the truth")
        XCTAssertEqual(hold.position(reported: 3, videoId: "b", playing: true, speed: 1, at: start.addingTimeInterval(1)), 3)
        XCTAssertEqual(hold.position(reported: 12, videoId: "a", playing: true, speed: 1, at: start.addingTimeInterval(-1)), 12)
    }
}
