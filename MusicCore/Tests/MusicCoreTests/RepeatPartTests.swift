import XCTest
@testable import MusicCore

final class RepeatPartTests: XCTestCase {
    func testAPartWaitsForItsEndAtTheSongsSpeed() {
        var part = RepeatPart(videoId: "a", start: 60)
        XCTAssertNil(part.wait(from: 70, speed: 1), "nothing repeats before the end is marked")
        XCTAssertTrue(part.finish(at: 80, duration: 200))
        XCTAssertEqual(part.wait(from: 70, speed: 1), 10)
        XCTAssertEqual(part.wait(from: 70, speed: 2), 5)
        XCTAssertEqual(part.wait(from: 85, speed: 1), 0, "past the end it goes back at once")
    }

    func testATooShortPartIsNotKeptAndTheSongsEndIsLeftOut() {
        var part = RepeatPart(videoId: "a", start: 60)
        XCTAssertFalse(part.finish(at: 61, duration: 200))
        XCTAssertFalse(part.finish(at: 40, duration: 200), "ended before it starts")
        XCTAssertNil(part.end)
        XCTAssertTrue(part.finish(at: 200, duration: 200))
        XCTAssertEqual(part.end, 199)
    }
}
