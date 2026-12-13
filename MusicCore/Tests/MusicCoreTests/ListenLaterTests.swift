import Foundation
import XCTest
@testable import MusicCore

/// Listen later: added in order and taken out, songs leave once played and lists once started,
/// capped, merged from a backup and read from files saved before it existed.
final class ListenLaterTests: XCTestCase {
    private let song = MediaItem(kind: .song, title: "Sun", artist: "Bea", videoId: "s")
    private let album = MediaItem(kind: .album, title: "Moon", artist: "Bea", browseId: "MPREb_moon")

    func testAddPlayAndLeave() {
        var library = LocalLibrary()
        XCTAssertTrue(library.toggleLater(album))
        XCTAssertTrue(library.toggleLater(song))
        XCTAssertFalse(library.toggleLater(MediaItem(kind: .artist, title: "Bea", browseId: "UCbea")), "not artists")
        XCTAssertFalse(library.toggleLater(MediaItem(kind: .song, title: "No ID")))
        XCTAssertEqual(library.later.map { $0.title }, ["Moon", "Sun"], "oldest first")
        library.recordPlay(MediaItem(kind: .song, title: "Other", videoId: "o"), at: Date())
        XCTAssertEqual(library.later.count, 2, "another song leaves it alone")
        library.recordPlay(song, at: Date())
        XCTAssertFalse(library.isLater(song), "a played song leaves")
        XCTAssertTrue(library.isLater(album))
        library.noteList(album)
        XCTAssertTrue(library.later.isEmpty, "a started list leaves")
        library.toggleLater(song)
        XCTAssertFalse(library.toggleLater(song), "toggling again takes it out")
        for index in 0...LocalLibrary.laterLimit {
            library.toggleLater(MediaItem(kind: .song, title: "Song", videoId: "v\(index)"))
        }
        XCTAssertEqual(library.later.count, LocalLibrary.laterLimit)
        XCTAssertEqual(library.later.first?.videoId, "v1", "the oldest goes")
    }

    func testMergeAndOlderFiles() throws {
        var mine = LocalLibrary()
        mine.toggleLater(song)
        var other = LocalLibrary()
        other.toggleLater(song)
        other.toggleLater(album)
        _ = mine.merge(other, now: Date())
        XCTAssertEqual(mine.later.map { $0.title }, ["Sun", "Moon"])
        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: data).later.count, 2)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "later")
        let old = try JSONSerialization.data(withJSONObject: object)
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: old).later.isEmpty)
    }
}
