import Foundation
import XCTest
@testable import MusicCore

/// Whole albums and playlists into the queue (synthetic songs).
final class QueueListTests: XCTestCase {
    private func songs(_ ids: [String]) -> [MediaItem] { ids.map { MediaItem(kind: .song, title: $0, videoId: $0) } }

    func testPlayNextPutsTheListFirstInOrderAndAddPutsItLast() {
        var upNext = UpNext()
        upNext.add(songs(["q"])[0])
        XCTAssertEqual(upNext.playNext(songs(["a", "b"]) + [MediaItem(kind: .song, title: "No ID")]), 2)
        XCTAssertEqual(upNext.add(songs(["y", "z"])), 2)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["a", "b", "q", "y", "z"])
        XCTAssertEqual(upNext.next?.videoId, "a")
    }

    func testTheQueueStopsAtItsLimit() {
        var upNext = UpNext()
        let many = songs((0..<(UpNext.queueLimit + 20)).map { "s\($0)" })
        XCTAssertEqual(upNext.add(many), UpNext.queueLimit)
        XCTAssertEqual(upNext.playNext(songs(["late"])), 0)
        XCTAssertEqual(upNext.queued.count, UpNext.queueLimit)
    }
}

/// Taking an artist out of the queue, and Undo for that and Clear.
final class QueueEditTests: XCTestCase {
    private func song(_ id: String, artist: String = "Amy") -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id)
    }

    func testRemoveQueuedByArtist() {
        var upNext = UpNext()
        _ = upNext.add([song("1", artist: "Amy"), song("2", artist: "Zed"), song("3", artist: "amy & Zed")])
        XCTAssertEqual(upNext.removeQueued(byArtist: "Amy"), 2, "a credit list counts its main artist")
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["2"])
    }

    func testRestoreAfterClearKeepsSongsQueuedSince() {
        var upNext = UpNext()
        _ = upNext.add([song("1"), song("2")])
        let earlier = upNext.queued
        upNext.clearQueued()
        _ = upNext.add([song("3")])
        upNext.restoreQueued(earlier)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["1", "2", "3"])
    }

    func testRestoreAfterRemovingAnArtistPutsTheOrderBack() {
        var upNext = UpNext()
        _ = upNext.add([song("1"), song("2", artist: "Zed"), song("3")])
        let earlier = upNext.queued
        upNext.removeQueued(byArtist: "Amy")
        upNext.restoreQueued(earlier)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["1", "2", "3"])
    }
}
