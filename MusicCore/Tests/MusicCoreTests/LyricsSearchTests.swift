import XCTest
@testable import MusicCore

final class LyricsSearchTests: XCTestCase {
    private let songs = [
        LyricsSearch.Song(item: MediaItem(kind: .song, title: "Small Hours", videoId: "a"),
                          lines: ["We don\u{2019}t sleep,", "", "the lamps burn low", "Café lights again"]),
        LyricsSearch.Song(item: MediaItem(kind: .song, title: "Kites", videoId: "b"), lines: ["Lamps in the harbour"]),
    ]

    func testWordsInARowFindTheLine() {
        XCTAssertEqual(LyricsSearch.find("lamps burn", in: songs).map(\.line), ["the lamps burn low"])
        XCTAssertEqual(LyricsSearch.find("dont sleep", in: songs).map(\.line), ["We don\u{2019}t sleep,"], "without the apostrophe")
        XCTAssertEqual(LyricsSearch.find("cafe LIGHTS", in: songs).map(\.item.title), ["Small Hours"])
        XCTAssertEqual(LyricsSearch.find("lamps", in: songs).map(\.item.title), ["Small Hours", "Kites"])
    }

    func testWordsOverTwoLinesFindTheFirst() {
        XCTAssertEqual(LyricsSearch.find("sleep the lamps", in: songs).map(\.line), ["We don\u{2019}t sleep,"])
    }

    func testShortOrMissingWordsFindNothing() {
        XCTAssertTrue(LyricsSearch.find("the", in: songs).isEmpty, "one short word is in every song")
        XCTAssertTrue(LyricsSearch.find("burn lamps", in: songs).isEmpty, "in another order")
        XCTAssertTrue(LyricsSearch.find("amps burn", in: songs).isEmpty, "from the middle of a word")
        XCTAssertTrue(LyricsSearch.find(" ", in: songs).isEmpty)
    }
}
