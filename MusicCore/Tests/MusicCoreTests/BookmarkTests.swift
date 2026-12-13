import Foundation
import XCTest
@testable import MusicCore

/// Bookmarks: whole seconds, nearby ones replaced, the limit, deleting and Undo, backups and
/// library files saved before bookmarks existed.
final class BookmarkTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func song(_ id: String?) -> MediaItem { MediaItem(kind: .song, title: "Song", artist: "Amy", videoId: id) }

    func testAddingKeepsWholeSecondsAndReplacesNearbyOnes() {
        var library = LocalLibrary()
        XCTAssertEqual(library.addBookmark(song("a"), at: 83.9, now: now)?.position, 83)
        library.addBookmark(song("a"), at: 86, now: now.addingTimeInterval(1))
        library.addBookmark(song("b"), at: 84, now: now.addingTimeInterval(2))
        library.addBookmark(song("a"), at: 120, now: now.addingTimeInterval(3))
        XCTAssertEqual(library.bookmarks.map(\.position), [120, 84, 86], "83 was replaced by 86; newest first")
        XCTAssertEqual(library.bookmarks(of: "a").map(\.position), [86, 120], "earliest first")
        XCTAssertEqual(library.bookmarks(of: nil), [])
        XCTAssertNil(library.addBookmark(song(nil), at: 10, now: now))
        XCTAssertEqual(library.addBookmark(song("c"), at: -3, now: now)?.position, 0)
    }

    func testLimitDeleteAndUndo() throws {
        var library = LocalLibrary()
        for index in 0..<(LocalLibrary.bookmarkLimit + 5) {
            library.addBookmark(song("s\(index)"), at: 10, now: now.addingTimeInterval(Double(index)))
        }
        XCTAssertEqual(library.bookmarks.count, LocalLibrary.bookmarkLimit)
        XCTAssertEqual(library.bookmarks.first?.item.videoId, "s\(LocalLibrary.bookmarkLimit + 4)")
        let middle = library.bookmarks[3]
        library.deleteBookmark(middle.id)
        XCTAssertFalse(library.bookmarks.contains(middle))
        library.restoreBookmark(middle)
        library.restoreBookmark(middle)
        XCTAssertEqual(library.bookmarks[3], middle, "back in its place, once")
    }

    func testBackupsAndOlderFiles() throws {
        var mine = LocalLibrary()
        let kept = try XCTUnwrap(mine.addBookmark(song("a"), at: 30, now: now))
        var other = LocalLibrary()
        other.bookmarks = [kept]
        other.addBookmark(song("b"), at: 40, now: now.addingTimeInterval(60))
        _ = mine.merge(other, now: now)
        XCTAssertEqual(mine.bookmarks.compactMap(\.item.videoId), ["b", "a"])

        let decoded = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(mine))
        XCTAssertEqual(decoded.bookmarks, mine.bookmarks)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: Data("{}".utf8)).bookmarks, [])
    }
}
