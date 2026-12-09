import Foundation
import XCTest
@testable import MusicCore

/// Sleep timer endings counted in songs or at the end of a phone list.
final class SleepCountdownTests: XCTestCase {
    func testEndOfThisSong() {
        var countdown = SleepCountdown(.songs(1), trackKey: "a")
        XCTAssertFalse(countdown.due(trackKey: "a", nearEnd: false, isLastInList: false))
        XCTAssertTrue(countdown.due(trackKey: "a", nearEnd: true, isLastInList: false))
    }

    func testAfterThreeSongsCountsTheOnePlaying() {
        var countdown = SleepCountdown(.songs(3), trackKey: "a")
        XCTAssertFalse(countdown.due(trackKey: "a", nearEnd: true, isLastInList: false), "first of three")
        XCTAssertFalse(countdown.due(trackKey: "b", nearEnd: false, isLastInList: false))
        XCTAssertEqual(countdown.songsLeft, 2)
        XCTAssertFalse(countdown.due(trackKey: "b", nearEnd: true, isLastInList: false))
        XCTAssertFalse(countdown.due(trackKey: "", nearEnd: false, isLastInList: false), "between songs")
        XCTAssertFalse(countdown.due(trackKey: "c", nearEnd: false, isLastInList: false))
        XCTAssertTrue(countdown.due(trackKey: "c", nearEnd: true, isLastInList: false))
    }

    func testAMissedEndPausesAsTheNextSongStarts() {
        var countdown = SleepCountdown(.songs(1), trackKey: "a")
        XCTAssertTrue(countdown.due(trackKey: "b", nearEnd: false, isLastInList: false))
        XCTAssertEqual(SleepCountdown(.songs(0), trackKey: "a").songsLeft, 1, "at least the song playing")
    }

    func testEndOfTheList() {
        var countdown = SleepCountdown(.endOfList, trackKey: "a")
        XCTAssertFalse(countdown.due(trackKey: "a", nearEnd: true, isLastInList: false), "more to come")
        XCTAssertFalse(countdown.due(trackKey: "b", nearEnd: false, isLastInList: true))
        XCTAssertTrue(countdown.due(trackKey: "b", nearEnd: true, isLastInList: true))
        var missed = SleepCountdown(.endOfList, trackKey: "a")
        XCTAssertFalse(missed.due(trackKey: "a", nearEnd: false, isLastInList: true))
        XCTAssertTrue(missed.due(trackKey: "radio", nearEnd: false, isLastInList: false), "a song after the list started")
    }
}
