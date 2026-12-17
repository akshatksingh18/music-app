import XCTest
@testable import MusicCore

final class HomeTilesTests: XCTestCase {
    private func list(_ id: String) -> MediaItem {
        MediaItem(kind: .playlist, title: id, browseId: id)
    }

    func testRecentListsComeFirstThenTheRestFillsEightEachOnce() {
        let recent = [list("a"), list("b")]
        let liked = [list("liked")]
        let playlists = [list("b"), list("c"), list("d"), list("e"), list("f"), list("g"), list("h")]
        let tiles = HomeTiles.pick([recent, liked, playlists])
        XCTAssertEqual(tiles.map(\.title), ["a", "b", "liked", "c", "d", "e", "f", "g"], "b once; stops at eight")
        XCTAssertEqual(HomeTiles.pick([[list("a")], []]).count, 1, "fewer when there are fewer")
    }

    func testAMixKeepsItsBandColour() {
        XCTAssertEqual(HomeTiles.band(for: "On repeat", palette: 6), HomeTiles.band(for: "On repeat", palette: 6))
        XCTAssertTrue((0..<6).contains(HomeTiles.band(for: "Discover", palette: 6)))
        XCTAssertEqual(HomeTiles.band(for: "x", palette: 0), 0)
    }
}
