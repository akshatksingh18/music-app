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

    func testSortingTheWholeQueue() {
        var upNext = UpNext()
        upNext.add(MediaItem(kind: .song, title: "beta", artist: "Zed", videoId: "1", duration: 300))
        upNext.add(MediaItem(kind: .song, title: "Alpha", artist: "Amy", videoId: "2"))
        upNext.add(MediaItem(kind: .song, title: "Gamma", artist: "Amy", videoId: "3", duration: 100))
        upNext.add(MediaItem(kind: .song, title: "Alpha", artist: "Bo", videoId: "4", duration: 200))
        let ids = { upNext.queued.compactMap { $0.videoId } }
        upNext.sortQueued(.title)
        XCTAssertEqual(ids(), ["2", "4", "1", "3"], "case ignored; equal titles keep their places")
        upNext.sortQueued(.artist)
        XCTAssertEqual(ids(), ["2", "3", "4", "1"], "by artist, then title")
        upNext.sortQueued(.shortest)
        XCTAssertEqual(ids(), ["3", "4", "1", "2"], "unknown lengths last")
        upNext.sortQueued(.longest)
        XCTAssertEqual(ids(), ["1", "4", "3", "2"])
        upNext.sortQueued(.reversed)
        XCTAssertEqual(ids(), ["2", "3", "4", "1"])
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

    func testAlbumsTogetherAndOut() {
        var upNext = UpNext()
        let a1 = MediaItem(kind: .song, title: "a1", artist: "Amy", album: "First", videoId: "a1", albumId: "MPREa")
        let b1 = MediaItem(kind: .song, title: "b1", artist: "Bo", album: "Second", videoId: "b1")
        let loose = MediaItem(kind: .song, title: "x", videoId: "x")
        let a2 = MediaItem(kind: .song, title: "a2", artist: "Amy", album: "First", videoId: "a2")
        let b2 = MediaItem(kind: .song, title: "b2", artist: "Bo & Cy", album: "second", videoId: "b2")
        let other = MediaItem(kind: .song, title: "o", artist: "Di", album: "Second", videoId: "o")
        upNext.add([a1, b1, loose, a2, b2, other])
        let ids = { upNext.queued.compactMap { $0.videoId } }
        upNext.sortQueued(.albums)
        XCTAssertEqual(ids(), ["a1", "a2", "b1", "b2", "x", "o"], "an album gathers at its first song; same name, other artist apart")
        XCTAssertEqual(upNext.queuedCount(fromAlbumOf: b1), 2)
        XCTAssertEqual(upNext.queuedCount(fromAlbumOf: a1), 2, "with and without an album page")
        XCTAssertEqual(upNext.queuedCount(fromAlbumOf: loose), 0, "no album, no group")
        XCTAssertEqual(upNext.removeQueued(fromAlbumOf: a2), 2)
        XCTAssertEqual(ids(), ["b1", "b2", "x", "o"])
        XCTAssertEqual(upNext.removeQueued(fromAlbumOf: loose), 0)
    }
}
