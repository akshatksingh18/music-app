import Foundation
import XCTest
@testable import MusicCore

/// The download queue's rules, with synthetic songs.
final class DownloadQueueTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: "Song \(id)", videoId: id) }
    private let none: (String) -> Bool = { _ in false }

    func testAddsEachSongOnceAndStartsInOrder() {
        var queue = DownloadQueue()
        XCTAssertEqual(queue.add([song("a"), song("b"), song("a"), MediaItem(kind: .song, title: "No ID")]).count, 2)
        XCTAssertEqual(queue.add([song("b"), song("c")]).map(\.videoId), ["c"])
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "a")
        XCTAssertNil(queue.start(isDone: none).item, "one at a time")
        XCTAssertTrue(queue.contains("a"))
        XCTAssertTrue(queue.contains("c"))
        XCTAssertFalse(queue.contains(nil))
        XCTAssertEqual(queue.add([song("a")]).count, 0, "the song downloading is not queued again")
        queue.finish()
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "b")
    }

    func testSongsAlreadyOnThePhoneArePassedOver() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b"), song("c")])
        let (item, skipped) = queue.start { $0 != "c" }
        XCTAssertEqual(item?.videoId, "c")
        XCTAssertEqual(skipped, ["a", "b"])
        queue.finish()
        let last = queue.start(isDone: none)
        XCTAssertNil(last.item)
        XCTAssertFalse(queue.isActive)
    }

    func testAFailedSongIsTriedOnceMoreThenListedAndCanBeQueuedAgain() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b")])
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.failCurrent(), .retrying)
        XCTAssertEqual(queue.waiting.map(\.videoId), ["a", "b"], "back at the front")
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "a")
        XCTAssertEqual(queue.failCurrent(), .failed)
        XCTAssertEqual(queue.failed.map(\.videoId), ["a"])
        XCTAssertNil(queue.failCurrent(), "nothing downloading")
        let again = queue.takeFailed()
        XCTAssertTrue(queue.failed.isEmpty)
        queue.add(again)
        XCTAssertEqual(queue.waiting.map(\.videoId), ["b", "a"])
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "b")
        queue.finish()
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.failCurrent(), .retrying, "queued again, it starts with no tries")
    }

    func testPauseDoesNotCountATry() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b")])
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.pause()?.videoId, "a")
        XCTAssertNil(queue.pause())
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "a")
        XCTAssertEqual(queue.failCurrent(), .retrying)
    }

    func testCancelSomeOrAll() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b"), song("c")])
        _ = queue.start(isDone: none)
        XCTAssertFalse(queue.cancel(["c"]))
        XCTAssertEqual(queue.waiting.map(\.videoId), ["b"])
        XCTAssertTrue(queue.cancel(["a", "x"]), "the song downloading was cancelled")
        XCTAssertNil(queue.current)
        queue.cancelAll()
        XCTAssertFalse(queue.isActive)
    }

    func testSavedKeepsTheSongDownloadingFirst() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b")])
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.saved.map(\.videoId), ["a", "b"])
        let reopened = DownloadQueue(saved: queue.saved)
        XCTAssertEqual(reopened.waiting.map(\.videoId), ["a", "b"])
        XCTAssertNil(reopened.current)
    }
}
