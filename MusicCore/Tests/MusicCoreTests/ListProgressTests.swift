import Foundation
import XCTest
@testable import MusicCore

/// Continue a phone list from the song it was at.
final class ListProgressTests: XCTestCase {
    private let items = ["a", "b", "c"].map { MediaItem(kind: .song, title: $0, videoId: $0) }

    func testContinuesFromTheLastSongStillInTheList() {
        var progress = ListProgress()
        XCTAssertNil(progress.continueIndex(inList: "phone:liked", items: items))
        XCTAssertTrue(progress.played("b", inList: "phone:liked"))
        XCTAssertFalse(progress.played("b", inList: "phone:liked"), "the same song changes nothing")
        XCTAssertEqual(progress.continueIndex(inList: "phone:liked", items: items), 1)
        XCTAssertNil(progress.continueIndex(inList: "phone:other", items: items))
        XCTAssertNil(progress.continueIndex(inList: nil, items: items))
    }

    func testFirstSongRemovedSongAndForgottenListOfferNothing() {
        var progress = ListProgress()
        progress.played("a", inList: "phone:1")
        XCTAssertNil(progress.continueIndex(inList: "phone:1", items: items), "Play already starts at the first song")
        progress.played("gone", inList: "phone:1")
        XCTAssertNil(progress.continueIndex(inList: "phone:1", items: items))
        progress.played("c", inList: "phone:1")
        progress.forget("phone:1")
        XCTAssertNil(progress.continueIndex(inList: "phone:1", items: items))
    }
}
