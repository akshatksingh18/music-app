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

    /// Don't suggest this artist: its songs (features too, or by page) leave suggestions but
    /// still play; unmarking brings them back; merged from a backup and kept in the file.
    func testDontSuggestAnArtist() throws {
        var library = LocalLibrary()
        let amy = song("a")
        let duet = MediaItem(kind: .song, title: "Duet", artist: "Bea & amy", videoId: "d")
        let paged = MediaItem(kind: .song, title: "Other", artist: "A. W.", videoId: "p", artistId: "UCamy")
        let bea = MediaItem(kind: .song, title: "Sun", artist: "Bea", videoId: "b")
        XCTAssertEqual(library.suggestable([amy, bea]).count, 2, "nothing marked")
        XCTAssertTrue(library.toggleUnsuggestedArtist(name: "Amy", id: "UCamy"))
        XCTAssertTrue(library.isArtistUnsuggested(name: "amy", id: nil))
        XCTAssertEqual(library.suggestable([amy, duet, paged, bea]).compactMap { $0.videoId }, ["b"])
        XCTAssertFalse(library.isBlocked(amy), "it still plays when chosen")
        XCTAssertFalse(library.isArtistHidden(name: "Amy", id: "UCamy"), "not the same as Don't play")
        var other = LocalLibrary()
        other.toggleUnsuggestedArtist(name: "Amy", id: "UCamy")
        other.toggleUnsuggestedArtist(name: "Cy", id: nil)
        _ = library.merge(other, now: Date())
        XCTAssertEqual(library.unsuggestedArtists.map { $0.title }, ["Amy", "Cy"])
        let saved = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(saved.unsuggestedArtists.count, 2)
        XCTAssertFalse(library.toggleUnsuggestedArtist(name: "Amy", id: "UCamy"))
        XCTAssertEqual(library.suggestable([amy, duet]).count, 2)
    }
}
