import Foundation
import XCTest
@testable import MusicCore

/// Library → Recently deleted: deleted phone playlists kept 30 days to restore.
final class DeletedPlaylistsTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: "A", videoId: id)
    }

    func testADeletedPlaylistIsKeptAndRestoredWithItsSongs() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Road trip", items: [song("a"), song("b")], at: start)
        library.playlists[0].folder = "Summer"
        library.deletePlaylist(id, at: start)
        XCTAssertTrue(library.playlists.isEmpty)
        let kept = try XCTUnwrap(library.recentlyDeleted(now: start.addingTimeInterval(day)).first)
        XCTAssertEqual(kept.playlist.name, "Road trip")
        XCTAssertEqual(kept.daysLeft(now: start.addingTimeInterval(day)), 29)
        XCTAssertEqual(kept.daysLeft(now: start.addingTimeInterval(29.5 * day)), 1)

        XCTAssertTrue(library.restoreDeleted(id))
        XCTAssertEqual(library.playlists.first?.items.compactMap(\.videoId), ["a", "b"])
        XCTAssertEqual(library.playlists.first?.folder, "Summer", "back in its folder")
        XCTAssertTrue(library.deletedPlaylists.isEmpty)
        XCTAssertFalse(library.restoreDeleted(id), "restored once")
    }

    func testDeletedPlaylistsGoAfter30DaysOrForGood() {
        var library = LocalLibrary()
        let old = library.createPlaylist(named: "Old", at: start)
        library.deletePlaylist(old, at: start)
        XCTAssertTrue(library.recentlyDeleted(now: start.addingTimeInterval(30 * day)).isEmpty, "gone after 30 days")
        let new = library.createPlaylist(named: "New", at: start)
        library.deletePlaylist(new, at: start.addingTimeInterval(31 * day))
        XCTAssertEqual(library.deletedPlaylists.map(\.playlist.name), ["New"], "the expired one is dropped")
        library.forgetDeleted(new)
        XCTAssertTrue(library.deletedPlaylists.isEmpty)
    }

    func testUndoingADeleteLeavesNothingInRecentlyDeleted() {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Mine", at: start)
        let change = library.deleteUndoably(id)
        XCTAssertEqual(library.deletedPlaylists.count, 1)
        if let change { library.undo(change, at: start) }
        XCTAssertEqual(library.playlists.map(\.id), [id])
        XCTAssertTrue(library.deletedPlaylists.isEmpty)
    }

    func testOldLibrariesWithoutDeletedPlaylistsStillRead() throws {
        let library = try JSONDecoder().decode(LocalLibrary.self, from: Data("{}".utf8))
        XCTAssertTrue(library.deletedPlaylists.isEmpty)
    }
}
