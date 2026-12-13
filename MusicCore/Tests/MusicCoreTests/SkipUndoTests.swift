import XCTest
@testable import MusicCore

final class SkipUndoTests: XCTestCase {
    func testOfferedOnlyForASongLeftMidway() {
        XCTAssertTrue(SkipUndo.offers(position: 60, duration: 200))
        XCTAssertTrue(SkipUndo.offers(position: 10, duration: 200))
        XCTAssertTrue(SkipUndo.offers(position: 30, duration: 0), "an unknown length counts as midway")
        XCTAssertFalse(SkipUndo.offers(position: 4, duration: 200), "a skip at the start is meant")
        XCTAssertFalse(SkipUndo.offers(position: 190, duration: 200), "so is one near the end")
    }

    func testGoesBackTwoSecondsBefore() {
        XCTAssertEqual(SkipUndo.resumePosition(61), 59)
        XCTAssertEqual(SkipUndo.resumePosition(1), 0)
    }

    func testUndoTakesBackOnlyTheNewSkip() {
        var library = LocalLibrary()
        let song = MediaItem(kind: .song, title: "A", videoId: "a")
        let earlier = Date(timeIntervalSince1970: 1_000_000)
        library.recordSkip(song, at: earlier)
        library.recordSkip(song, at: earlier.addingTimeInterval(600))
        library.forgetSkip(of: "a", since: earlier.addingTimeInterval(599))
        XCTAssertEqual(library.skips.map(\.at), [earlier])
        library.forgetSkip(of: "a", since: earlier.addingTimeInterval(599))
        XCTAssertEqual(library.skips.count, 1, "an older skip stays")
    }
}
