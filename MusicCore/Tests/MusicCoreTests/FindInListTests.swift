import Foundation
import XCTest
@testable import MusicCore

/// Find in an album or playlist page.
final class FindInListTests: XCTestCase {
    private let song = MediaItem(kind: .song, title: "Halo", artist: "Beyoncé", album: "I Am... Sasha Fierce", videoId: "a")

    func testEveryWordInTitleArtistOrAlbumIgnoringCaseAndAccents() {
        XCTAssertTrue(song.matches(""))
        XCTAssertTrue(song.matches("  "))
        XCTAssertTrue(song.matches("halo"))
        XCTAssertTrue(song.matches("beyonce HALO"))
        XCTAssertTrue(song.matches("sasha"))
        XCTAssertFalse(song.matches("halo adele"))
        XCTAssertTrue(MediaItem(kind: .song, title: "T", subtitle: "Mira • Album", videoId: "b").matches("mira"), "the subtitle counts")
    }
}
