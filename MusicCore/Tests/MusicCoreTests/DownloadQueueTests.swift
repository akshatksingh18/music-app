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
        queue.finish("a")
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "b")
    }

    func testSongsAlreadyOnThePhoneArePassedOver() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b"), song("c")])
        let (item, skipped) = queue.start { $0 != "c" }
        XCTAssertEqual(item?.videoId, "c")
        XCTAssertEqual(skipped, ["a", "b"])
        queue.finish("c")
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
        queue.finish("b")
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.failCurrent(), .retrying, "queued again, it starts with no tries")
    }

    func testPauseDoesNotCountATry() {
        var queue = DownloadQueue()
        queue.add([song("a"), song("b")])
        _ = queue.start(isDone: none)
        XCTAssertEqual(queue.pause().map(\.videoId), ["a"])
        XCTAssertTrue(queue.pause().isEmpty)
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "a")
        XCTAssertEqual(queue.failCurrent(), .retrying)
    }

    /// Songs a to f: a, b and c finishing, the page on d, e and f waiting.
    private func overlapping() -> DownloadQueue {
        var queue = DownloadQueue()
        queue.add(["a", "b", "c", "d", "e", "f"].map(song))
        for _ in 0..<3 {
            _ = queue.start(isDone: none)
            XCTAssertTrue(queue.leaveCurrent())
        }
        _ = queue.start(isDone: none)
        return queue
    }

    func testThePageGoesOnWhileSongsFinish() {
        var queue = overlapping()
        XCTAssertEqual(queue.downloading.map(\.videoId), ["a", "b", "c", "d"])
        XCTAssertFalse(queue.leaveCurrent(), "enough songs are finishing")
        XCTAssertEqual(queue.add([song("b")]).count, 0, "a song finishing is not queued again")
        XCTAssertTrue(queue.isFinishing("b"))
        XCTAssertFalse(queue.isFinishing("d"))
        XCTAssertTrue(queue.isDownloading("d"))
        XCTAssertFalse(queue.isDownloading("e"))
        queue.finish("b")
        XCTAssertEqual(queue.current?.videoId, "d", "the page keeps its song")
        XCTAssertTrue(queue.leaveCurrent())
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "e")
        XCTAssertEqual(queue.saved.map(\.videoId), ["a", "c", "d", "e", "f"])
    }

    func testTheLastSongKeepsThePage() {
        var queue = DownloadQueue()
        XCTAssertFalse(queue.leaveCurrent())
        queue.add([song("a")])
        _ = queue.start(isDone: none)
        XCTAssertFalse(queue.leaveCurrent(), "nothing waits for the page")
        XCTAssertEqual(queue.current?.videoId, "a")
    }

    func testSongsWhoseFilesDoNotComeGoBackWithoutATry() {
        var queue = overlapping()
        XCTAssertEqual(queue.returnFinishing(["b", "d", "x"]).map(\.videoId), ["b"], "only songs finishing")
        XCTAssertEqual(queue.waiting.map(\.videoId), ["b", "e", "f"])
        XCTAssertEqual(queue.returnFinishing().map(\.videoId), ["a", "c"])
        XCTAssertEqual(queue.waiting.map(\.videoId), ["a", "c", "b", "e", "f"])
        queue.finish("d")
        XCTAssertEqual(queue.start(isDone: none).item?.videoId, "a")
        XCTAssertEqual(queue.failCurrent(), .retrying)
    }

    func testPauseAndCancelCoverSongsFinishing() {
        var queue = overlapping()
        XCTAssertFalse(queue.cancel(["b"]), "the page is not on it")
        XCTAssertEqual(queue.pause().map(\.videoId), ["a", "c", "d"])
        XCTAssertEqual(queue.waiting.map(\.videoId), ["a", "c", "d", "e", "f"])
        XCTAssertTrue(queue.downloading.isEmpty)
        queue = overlapping()
        queue.cancelAll()
        XCTAssertFalse(queue.isActive)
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
