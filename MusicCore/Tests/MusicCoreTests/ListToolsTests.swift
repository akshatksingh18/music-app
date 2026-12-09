import Foundation
import XCTest
@testable import MusicCore

/// Removing duplicates from a phone list and sharing it as text (synthetic songs).
final class ListToolsTests: XCTestCase {
    private func song(_ id: String, _ title: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: title, artist: artist, videoId: id)
    }

    func testLaterCopiesByIdOrTitleAndMainArtist() {
        let items = [
            song("a", "Halo", "Beyoncé"),
            song("b", "halo", "Beyonce"),            // same song, another ID
            song("c", "Halo", "Beyoncé & Jay-Z"),    // same main artist
            song("a", "Halo", "Beyoncé"),            // same ID
            song("d", "Halo", "Florence + the Machine"),
            song("e", "Halo (Remix)", "Beyoncé"),
        ]
        XCTAssertEqual(Array(LocalLibrary.duplicateOffsets(items)), [1, 2, 3])
        XCTAssertTrue(LocalLibrary.duplicateOffsets([]).isEmpty)
    }

    func testShareTextListsTheSongsInOrder() {
        let text = LocalLibrary.shareText(name: "Road trip", items: [
            song("a", "Halo", "Beyoncé"),
            MediaItem(kind: .album, title: "Not a song", browseId: "MPRE1"),
            MediaItem(kind: .song, title: "Untitled", videoId: "b"),
        ])
        XCTAssertEqual(text, "Road trip (2 songs)\n1. Halo – Beyoncé\n2. Untitled")
    }
}
