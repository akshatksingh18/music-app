import XCTest
@testable import MusicCore

/// The list after the queued songs: taken over from YouTube Music, shuffled, edited, refilled.
final class UpNextListTests: XCTestCase {
    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Artist \(id)", videoId: id)
    }

    private func songs(_ ids: String) -> [MediaItem] { ids.map { song(String($0)) } }

    private func ids(_ items: [MediaItem]) -> String { items.compactMap(\.videoId).joined() }

    private func radio(after: String = "cdefgh") -> UpNext {
        var upNext = UpNext()
        upNext.takeOver(before: songs("a"), current: song("b"), after: songs(after), name: "b radio", playlistId: "RDAMVMb")
        return upNext
    }

    func testTakingOverKeepsOrderQueueAndPrevious() {
        var upNext = UpNext()
        upNext.add(song("q"))
        upNext.takeOver(before: songs("a"), current: song("b"), after: songs("cd"), name: "Hits", playlistId: "PL1")
        XCTAssertEqual(ids(upNext.queued), "q")
        XCTAssertEqual(ids(upNext.context), "cd")
        XCTAssertEqual(upNext.tail, PageTail(playlistId: "PL1", lastVideoId: "d"))
        XCTAssertFalse(upNext.isRadio)
        XCTAssertEqual(upNext.stepBack()?.videoId, "a")
        XCTAssertEqual(ids(upNext.context), "bcd")
    }

    func testAListTakenOverOnItsLastSongStartsAgainOnceNothingFollows() {
        var upNext = UpNext()
        upNext.takeOver(before: songs("ab"), current: song("c"), after: [], name: "Hits", playlistId: "PL1")
        XCTAssertFalse(upNext.loopIfFinished(last: "c"))
        upNext.extend(with: [])
        XCTAssertTrue(upNext.loopIfFinished(last: "c"))
        XCTAssertEqual(ids(upNext.context), "abc")
    }

    func testShuffleTurnsOnAndOffInTheListsOwnOrder() {
        var upNext = radio()
        XCTAssertFalse(upNext.isShuffled)
        upNext.shuffleContext()
        XCTAssertTrue(upNext.isShuffled)
        XCTAssertEqual(Set(ids(upNext.context)), Set("cdefgh"))
        upNext.unshuffleContext()
        XCTAssertFalse(upNext.isShuffled)
        XCTAssertEqual(ids(upNext.context), "cdefgh")
    }

    func testShufflingAgainKeepsTheSongsAndTheListsOwnOrder() {
        var upNext = radio(after: "cdefghijklmnopqrstuv")
        upNext.shuffleContext()
        let first = ids(upNext.context)
        upNext.shuffleContext()
        XCTAssertNotEqual(ids(upNext.context), first)
        XCTAssertEqual(Set(ids(upNext.context)), Set(first))
        upNext.unshuffleContext()
        XCTAssertEqual(ids(upNext.context), "cdefghijklmnopqrstuv")
    }

    func testShuffleOffCarriesOnAfterTheSongPlaying() {
        var upNext = radio()
        upNext.shuffleContext()
        upNext.nowPlaying(song("e"))
        upNext.unshuffleContext()
        XCTAssertEqual(ids(upNext.context), "fgh")
    }

    func testAListStartedShuffledKnowsItsOrder() {
        var upNext = UpNext()
        upNext.startContext(songs("adb"), name: "Mix", first: song("c"), shuffled: true, order: songs("abcd"))
        upNext.nowPlaying(song("c"))
        XCTAssertTrue(upNext.isShuffled)
        upNext.unshuffleContext()
        XCTAssertEqual(ids(upNext.context), "d")
        XCTAssertEqual(ids(upNext.fullContext), "abcd")
    }

    func testRemovedSongsStayOut() {
        var upNext = radio()
        upNext.shuffleContext()
        let place = upNext.context.firstIndex { $0.videoId == "e" }!
        XCTAssertFalse(upNext.removeContext(at: place, expecting: "zz"))
        XCTAssertTrue(upNext.removeContext(at: place, expecting: "e"))
        upNext.unshuffleContext()
        XCTAssertEqual(ids(upNext.context), "cdfgh")
        XCTAssertFalse(ids(upNext.fullContext).contains("e"))
    }

    func testUndoingARemoval() {
        var upNext = radio()
        let before = upNext
        upNext.removeContext(at: 1, expecting: "d")
        var same = upNext
        same.undo(to: before, item: song("d"))
        XCTAssertEqual(same, before)
        upNext.started("c")
        upNext.nowPlaying(song("c"))
        upNext.undo(to: before, item: song("d"))
        XCTAssertEqual(ids(upNext.context), "defgh")
    }

    func testDraggingAndRaisingSongs() {
        var upNext = radio(after: "cdef")
        upNext.moveContext(from: IndexSet(integer: 3), to: 0)
        XCTAssertEqual(ids(upNext.context), "fcde")
        XCTAssertEqual(ids(upNext.fullContext), "abfcde")
        XCTAssertTrue(upNext.queueFromContext(at: 2, expecting: "d"))
        XCTAssertEqual(upNext.next?.videoId, "d")
        XCTAssertEqual(ids(upNext.context), "fce")
    }

    func testARaisedSongIsNotTwiceAfterShuffleOff() {
        var upNext = radio()
        upNext.shuffleContext()
        upNext.queueFromContext(at: upNext.context.firstIndex { $0.videoId == "g" }!, expecting: "g")
        upNext.unshuffleContext()
        XCTAssertEqual(ids(upNext.context), "cdefh")
    }

    func testRefillAddsOnlyNewSongsAndEndsWithNone() {
        var upNext = radio(after: "cde")
        XCTAssertTrue(upNext.needsMore)
        upNext.extend(with: songs("eadxyz"))
        XCTAssertEqual(ids(upNext.context), "cdexyz")
        XCTAssertEqual(upNext.tail?.lastVideoId, "z")
        XCTAssertFalse(upNext.needsMore)
        upNext.extend(with: songs("xyz"))
        XCTAssertNil(upNext.tail)
        XCTAssertFalse(upNext.isRadio)
    }

    func testTuningReplacesWhatFollows() {
        var upNext = radio()
        upNext.shuffleContext()
        upNext.replaceRest(with: songs("xy"), playlistId: "RDATb", params: "p")
        XCTAssertEqual(ids(upNext.context), "xy")
        XCTAssertFalse(upNext.isShuffled)
        XCTAssertEqual(upNext.tail, PageTail(playlistId: "RDATb", params: "p", lastVideoId: "y"))
        upNext.extend(with: songs("z"))
        XCTAssertEqual(upNext.tail?.params, "p")
    }

    func testRepeatTurnedOffAgainEndsTheList() {
        var upNext = UpNext()
        upNext.startContext(songs("b"), name: "Mix", first: song("a"))
        upNext.started("b")
        XCTAssertTrue(upNext.loopIfFinished(last: "b"))
        upNext.unloop()
        XCTAssertNil(upNext.next)
        XCTAssertTrue(upNext.loopIfFinished(last: "b"))
        upNext.started("a")
        upNext.unloop()
        XCTAssertEqual(ids(upNext.context), "b")
    }

    func testSavedAndReadBack() throws {
        var upNext = radio()
        upNext.shuffleContext()
        XCTAssertEqual(try JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(upNext)), upNext)
        let old = try JSONDecoder().decode(UpNext.self, from: Data(#"{"contextName":"Mix"}"#.utf8))
        XCTAssertNil(old.tail)
        XCTAssertFalse(old.isShuffled)
    }

    // MARK: The page's queue

    private func page(_ list: String, current: Int) -> QueuePage {
        QueuePage(playlistId: "RDb", entries: songs(list).enumerated().map {
            QueueEntry(item: $0.element, isCurrent: $0.offset == current, index: $0.offset)
        }, lyricsBrowseId: "L", relatedBrowseId: "R")
    }

    func testTheQueueKeepsItsOrderAsSongsPass() throws {
        let moved = try XCTUnwrap(page("abcd", current: 0).moved(to: "c"))
        XCTAssertEqual(ids(moved.earlier.map(\.item)), "ab")
        XCTAssertEqual(ids(moved.upcoming.map(\.item)), "d")
        XCTAssertNil(moved.lyricsBrowseId, "the lyrics were the last song's")
        XCTAssertNil(page("abcd", current: 0).moved(to: "z"))
        let more = moved.refreshed(with: page("caxy", current: 0))
        XCTAssertEqual(ids(more.upcoming.map(\.item)), "dxy")
        XCTAssertEqual(more.lyricsBrowseId, "L")
        XCTAssertEqual(ids(page("abcdefgh", current: 0).refreshed(with: page("axy", current: 0)).upcoming.map(\.item)), "bcdefgh")
    }

    // MARK: A song giving way to the next

    func testTheNextSongsIDWithTheLastSongsNamesIsNotBelieved() {
        var change = SongChange()
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(change.isSettled(videoId: "a", names: "A", now: start))
        XCTAssertFalse(change.isSettled(videoId: "b", names: "A", now: start + 1))
        XCTAssertFalse(change.isSettled(videoId: "b", names: "", now: start + 1.5))
        XCTAssertTrue(change.isSettled(videoId: "b", names: "B", now: start + 2))
        XCTAssertTrue(change.isSettled(videoId: "b", names: "B", now: start + 60))
    }

    func testNamesFirstThenTheID() {
        var change = SongChange()
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(change.isSettled(videoId: "a", names: "A", now: start))
        XCTAssertFalse(change.isSettled(videoId: "a", names: "B", now: start + 1))
        XCTAssertTrue(change.isSettled(videoId: "b", names: "B", now: start + 2))
    }

    func testTwoSongsWithTheSameNamesAreBelievedAfterAWhile() {
        var change = SongChange()
        let start = Date(timeIntervalSince1970: 0)
        XCTAssertTrue(change.isSettled(videoId: "a", names: "A", now: start))
        XCTAssertFalse(change.isSettled(videoId: "b", names: "A", now: start + 1))
        XCTAssertTrue(change.isSettled(videoId: "b", names: "A", now: start + 1 + SongChange.patience))
    }
}
