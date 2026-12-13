import Foundation
import XCTest
@testable import MusicCore

/// Downloaded phone lists following their songs, with synthetic IDs.
final class DownloadedListsTests: XCTestCase {
    func testOnlySongsAddedSinceDownload() {
        var lists = DownloadedLists()
        lists.keep("phone:liked", songs: ["a", "b"])
        XCTAssertTrue(lists.contains("phone:liked"))
        XCTAssertFalse(lists.contains(nil))
        XCTAssertEqual(lists.added(to: "phone:liked", now: ["a", "b"]), [])
        XCTAssertEqual(lists.added(to: "phone:liked", now: ["c", "a", "b"]), ["c"])
        XCTAssertEqual(lists.added(to: "phone:liked", now: ["c", "a", "b"]), [], "compared once")
        XCTAssertEqual(lists.added(to: "phone:other", now: ["x"]), [], "a list not kept adds nothing")
    }

    func testARemovedDownloadStaysRemovedButARemovedSongAddedBackCounts() {
        var lists = DownloadedLists()
        lists.keep("p", songs: ["a", "b"])
        // Removing b's download leaves the list as it was: nothing to download again.
        XCTAssertEqual(lists.added(to: "p", now: ["a", "b"]), [])
        // b taken out of the list, then added back.
        XCTAssertEqual(lists.added(to: "p", now: ["a"]), [])
        XCTAssertEqual(lists.added(to: "p", now: ["a", "b"]), ["b"])
    }

    func testListsReadLateKeepTheirSongsAndOnesKeptSince() {
        var saved = DownloadedLists()
        saved.keep("p", songs: ["a", "b"])
        saved.keep("q", songs: ["x"])
        var meanwhile = DownloadedLists()
        meanwhile.keep("p", songs: ["a", "b", "c"])
        meanwhile.keep("r", songs: ["y"])
        var recovered = meanwhile.recovered(saved)
        XCTAssertEqual(recovered.listIds, ["p", "q", "r"])
        XCTAssertEqual(recovered.added(to: "p", now: ["a", "b", "c"]), ["c"], "the saved songs win: c still downloads")
    }

    func testDropAndRemoveAll() {
        var lists = DownloadedLists()
        lists.keep("p", songs: ["a"])
        lists.keep("q", songs: [])
        XCTAssertTrue(lists.drop("p"))
        XCTAssertFalse(lists.drop("p"))
        XCTAssertEqual(lists.listIds, ["q"])
        lists.removeAll()
        XCTAssertTrue(lists.listIds.isEmpty)
    }

    func testSyncDownloadsNewSongsInListOrderOnceAndForgetsGoneLists() {
        var lists = DownloadedLists()
        lists.keep("liked", songs: ["a"])
        lists.keep("mix", songs: ["m"])
        lists.keep("gone", songs: ["g"])
        let now: [String: [String]] = ["liked": ["d", "a", "c"], "mix": ["m", "c", "e"]]
        let (toDownload, changed) = lists.sync { now[$0] }
        XCTAssertTrue(changed)
        XCTAssertEqual(Set(toDownload), ["d", "c", "e"])
        XCTAssertEqual(toDownload.count, 3, "a song new to two lists downloads once")
        XCTAssertEqual(Array(toDownload.prefix(2)), ["d", "c"], "liked comes before mix; its order is kept")
        XCTAssertFalse(lists.contains("gone"))
        let again = lists.sync { now[$0] }
        XCTAssertEqual(again.toDownload, [])
        XCTAssertFalse(again.changed)
    }

    func testSavesAndReads() throws {
        var lists = DownloadedLists()
        lists.keep("phone:liked", songs: ["a", "b"])
        let copy = try JSONDecoder().decode(DownloadedLists.self, from: JSONEncoder().encode(lists))
        XCTAssertEqual(copy, lists)
    }

    /// Smart downloads: On repeat kept downloaded picks up songs as they start being played most.
    func testOnRepeatKeptDownloadedFollowsWhatIsPlayedMost() {
        let now = Date(timeIntervalSince1970: 1_799_604_000)
        func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: id, videoId: id) }
        func plays(_ id: String, _ count: Int, hoursAgo: Double = 1) -> [Play] {
            (0..<count).map { Play(item: song(id), at: now.addingTimeInterval(-hoursAgo * 3600 - Double($0) * 600)) }
        }
        var history = plays("a", 3) + plays("b", 2) + plays("c", 1)
        func onRepeat() -> [String] { Mixes.onRepeat(history: history, now: now).compactMap(\.videoId) }
        XCTAssertEqual(onRepeat(), ["a", "b"], "played twice or more")
        var lists = DownloadedLists()
        lists.keep(Mixes.onRepeatListId, songs: onRepeat())
        XCTAssertEqual(lists.sync { _ in onRepeat() }.toDownload, [])
        history += plays("c", 1, hoursAgo: 0.5)
        let sync = lists.sync { $0 == Mixes.onRepeatListId ? onRepeat() : nil }
        XCTAssertEqual(sync.toDownload, ["c"], "c now played twice joins On repeat and downloads")
        XCTAssertTrue(lists.contains(Mixes.onRepeatListId))
        // Plays older than 30 days leave On repeat; nothing new downloads.
        history = plays("a", 3, hoursAgo: 24 * 40)
        XCTAssertEqual(lists.sync { _ in onRepeat() }.toDownload, [])
    }
}
