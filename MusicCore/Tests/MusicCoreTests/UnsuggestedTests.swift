import Foundation
import XCTest
@testable import MusicCore

/// Don't suggest: marked and unmarked, capped, left out of suggestions with hidden songs, not
/// blocked from playing, merged from a backup and read from files saved before it existed.
final class UnsuggestedTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: "Song \(id)", artist: "Amy", videoId: id) }

    func testToggleCapAndIds() {
        var library = LocalLibrary()
        XCTAssertTrue(library.toggleUnsuggested(song("a")))
        XCTAssertTrue(library.isUnsuggested("a"))
        XCTAssertFalse(library.isBlocked(song("a")), "it still plays when chosen")
        library.toggleHidden(song("h"))
        XCTAssertEqual(library.unsuggestableIds, ["a", "h"])
        XCTAssertFalse(library.toggleUnsuggested(song("a")))
        XCTAssertFalse(library.isUnsuggested("a"))
        XCTAssertFalse(library.toggleUnsuggested(MediaItem(kind: .song, title: "No ID")))
        for index in 0...LocalLibrary.unsuggestedLimit { library.toggleUnsuggested(song("s\(index)")) }
        XCTAssertEqual(library.unsuggested.count, LocalLibrary.unsuggestedLimit)
        XCTAssertEqual(library.unsuggested.first?.videoId, "s\(LocalLibrary.unsuggestedLimit)", "newest first")
        XCTAssertFalse(library.isUnsuggested("s0"), "the oldest goes")
    }

    func testMergeAndOlderFiles() throws {
        var mine = LocalLibrary()
        mine.toggleUnsuggested(song("a"))
        var other = LocalLibrary()
        other.toggleUnsuggested(song("a"))
        other.toggleUnsuggested(song("b"))
        _ = mine.merge(other, now: Date())
        XCTAssertEqual(mine.unsuggested.compactMap(\.videoId), ["a", "b"])
        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: data).unsuggested.count, 2)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "unsuggested")
        let old = try JSONSerialization.data(withJSONObject: object)
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: old).unsuggested.isEmpty)
    }
}
