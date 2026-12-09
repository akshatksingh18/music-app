import Foundation
import XCTest
@testable import MusicCore

/// Undo for removals from the phone library (synthetic data).
final class LibraryChangeTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_799_604_000)

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Mira", videoId: id)
    }

    private func ids(_ library: LocalLibrary, _ id: UUID) -> [String]? {
        library.playlists.first { $0.id == id }?.items.compactMap(\.videoId)
    }

    func testUnlikeReturnsToItsOldPlace() throws {
        var library = LocalLibrary()
        library.like([song("a"), song("b"), song("c")])
        XCTAssertEqual(library.liked.compactMap(\.videoId), ["a", "b", "c"])
        let change = try XCTUnwrap(library.unlike(["b"]))
        XCTAssertFalse(library.isLiked("b"))
        XCTAssertNil(library.unlike(["x"]), "nothing to undo")
        library.undo(change, at: now)
        XCTAssertEqual(library.liked.compactMap(\.videoId), ["a", "b", "c"])
        library.toggleLike(song("d"))
        let again = try XCTUnwrap(library.unlike(["a", "c"]))
        library.undo(again, at: now)
        XCTAssertEqual(library.liked.compactMap(\.videoId), ["d", "a", "b", "c"])
    }

    func testUndoDoesNotDuplicateASongLikedAgain() throws {
        var library = LocalLibrary()
        library.like([song("a")])
        let change = try XCTUnwrap(library.unlike(["a"]))
        library.toggleLike(song("a"))
        library.undo(change, at: now)
        XCTAssertEqual(library.liked.compactMap(\.videoId), ["a"])
    }

    func testRemovedSongsGoBackInTheirOrderAndPlaysAreKept() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Runs", items: ["a", "b", "c", "d"].map(song), at: now)
        let change = try XCTUnwrap(library.removeUndoably(at: [1, 3], fromPlaylist: id, at: now))
        XCTAssertEqual(ids(library, id), ["a", "c"])
        library.recordPlay(song("a"), at: now)
        library.undo(change, at: now)
        XCTAssertEqual(ids(library, id), ["a", "b", "c", "d"])
        XCTAssertEqual(library.history.count, 1, "changes since are kept")
        XCTAssertNil(library.removeUndoably(at: [9], fromPlaylist: id, at: now))
        XCTAssertNil(library.removeUndoably(at: [0], fromPlaylist: UUID(), at: now))
    }

    func testTheCheckmarkRemovalUndoes() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Runs", items: ["a", "b"].map(song), at: now)
        let change = try XCTUnwrap(library.removeUndoably("a", fromPlaylist: id, at: now))
        XCTAssertNil(library.removeUndoably("a", fromPlaylist: id, at: now))
        library.undo(change, at: now)
        XCTAssertEqual(ids(library, id), ["a", "b"])
    }

    func testADeletedPlaylistComesBackOnce() throws {
        var library = LocalLibrary()
        let first = library.createPlaylist(named: "One", items: [song("a")], at: now)
        let second = library.createPlaylist(named: "Two", items: [song("b")], at: now)
        let before = library.playlists.map(\.id)
        let change = try XCTUnwrap(library.deleteUndoably(first))
        XCTAssertNil(library.deleteUndoably(first))
        library.undo(change, at: now)
        XCTAssertEqual(library.playlists.map(\.id), before)
        library.undo(change, at: now)
        XCTAssertEqual(library.playlists.count, 2)
        XCTAssertEqual(ids(library, first), ["a"])
        XCTAssertTrue(library.playlists.contains { $0.id == second })
    }
}
