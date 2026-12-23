import Foundation
import XCTest
@testable import MusicCore

/// Finding songs by several words, without accents and with a typing mistake.
final class SearchWordsTests: XCTestCase {
    private func song(_ title: String, _ artist: String, album: String = "") -> MediaItem {
        MediaItem(kind: .song, title: title, artist: artist, album: album, videoId: title)
    }

    private var songs: [MediaItem] {
        [song("Halo", "Beyoncé"), song("Marigold", "Paper Lanterns"), song("Glass Harbour", "Mira Vale", album: "Coastlines")]
    }

    func testWordsInAnyOrderAcrossFieldsWithoutAccents() {
        XCTAssertEqual(songs.matching("beyonce halo").map(\.title), ["Halo"])
        XCTAssertEqual(songs.matching("  mira glass ").map(\.title), ["Glass Harbour"])
        XCTAssertEqual(songs.matching("coast").map(\.title), ["Glass Harbour"], "by album, part way through a word")
        XCTAssertEqual(songs.matching(" ").count, 3, "nothing typed keeps the list")
        XCTAssertEqual(songs.matching("halo mira"), [], "every word counts")
    }

    func testATypingMistakeStillFindsTheSong() {
        XCTAssertEqual(songs.matching("marigodl").map(\.title), ["Marigold"], "swapped letters")
        XCTAssertEqual(songs.matching("harbor").map(\.title), ["Glass Harbour"], "a missing letter")
        XCTAssertEqual(songs.matching("mira harbuor").map(\.title), ["Glass Harbour"], "one word right, one not")
        XCTAssertEqual(songs.matching("marrigolld").map(\.title), ["Marigold"], "two mistakes in a long word")
        XCTAssertEqual(songs.matching("lnatern").map(\.title), ["Marigold"], "part of a word, swapped")
        XCTAssertEqual(songs.matching("mra"), [], "short words must be right")
        XCTAssertEqual(songs.matching("tarigold"), [], "the first letter must be right")
    }

    func testMistakesAreAllowedOnlyWhenNothingMatches() {
        let close = [song("Lover", "A"), song("Lower", "B")]
        XCTAssertEqual(close.matching("lover").map(\.title), ["Lover"])
        XCTAssertEqual(Set(close.matching("lovwr").map(\.title)), ["Lover"])
    }

    func testLibrarySearchAllowsMistakesUnlessToldNotTo() {
        var library = LocalLibrary()
        library.liked = songs
        library.playlists = [LocalPlaylist(name: "Night Drive", items: [], updated: Date())]
        XCTAssertEqual(library.search("harbor").songs.map(\.title), ["Glass Harbour"])
        XCTAssertEqual(library.search("nihgt drive").playlists.map(\.name), ["Night Drive"])
        XCTAssertTrue(library.search("harbor", allowingTypos: false).isEmpty)
    }
}
