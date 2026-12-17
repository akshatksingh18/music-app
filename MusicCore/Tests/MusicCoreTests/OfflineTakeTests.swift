import XCTest
@testable import MusicCore

final class OfflineTakeTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    func testContainerFromMime() {
        XCTAssertEqual(MediaContainer(mime: "audio/mp4; codecs=\"mp4a.40.2\""), .mp4)
        XCTAssertEqual(MediaContainer(mime: "audio/webm; codecs=\"opus\""), .webm)
        XCTAssertEqual(MediaContainer(mime: "audio/aac"), .other)
        XCTAssertEqual(MediaContainer.mp4.fileExtension, "m4a")
    }

    func testWholeSongInOrder() {
        var take = OfflineTake(videoId: "a", take: 1, mime: "audio/mp4", startedAt: start)
        take.add(index: 0, box: "ftyp", size: 900)
        take.add(index: 1, box: "moof", size: 100_000)
        take.add(index: 2, box: "moof", size: 100_000)
        take.noteSeek(at: 0)
        take.notePosition(178, duration: 180)
        take.finished = true
        XCTAssertEqual(take.bytes, 200_900)
        XCTAssertTrue(take.isWholeSong)
        XCTAssertEqual(take.verdict, "Whole song")
        XCTAssertEqual(take.fileName, "a-1-1800000000.m4a")
    }

    func testProblemsAreNamed() {
        var take = OfflineTake(videoId: "a", take: 2, mime: "audio/webm", startedAt: start)
        take.add(index: 0, box: "ebml", size: 10)
        take.add(index: 3, box: "cluster", size: 10)
        take.add(index: 4, box: "ebml", size: 10)
        take.noteSeek(at: 60)
        take.notePosition(90, duration: 200)
        take.finished = true
        XCTAssertEqual(take.missedChunks, 2)
        XCTAssertFalse(take.isWholeSong)
        XCTAssertEqual(take.verdict, "2 headers (quality changed), 2 pieces lost, jumped 1×, stopped at 90 of 200 s")
    }

    func testTrimKeepsNewest() {
        var takes = (0..<5).map { OfflineTake(videoId: "v\($0)", take: 1, mime: "audio/mp4", startedAt: start.addingTimeInterval(Double($0))) }
        let removed = OfflineTake.trim(&takes, limit: 3)
        XCTAssertEqual(takes.map(\.videoId), ["v4", "v3", "v2"])
        XCTAssertEqual(removed.map(\.videoId), ["v1", "v0"])
    }

    func testAWholeFileNeedsTheSongsLengthToBeKept() {
        var played = OfflineTake(videoId: "v1", take: 1, mime: "audio/webm", startedAt: Date())
        var fetched = OfflineTake(videoId: "v1", take: OfflineTake.wholeFileBase, mime: "audio/webm", startedAt: Date())
        XCTAssertFalse(played.isWholeFile)
        XCTAssertTrue(fetched.isWholeFile)
        XCTAssertTrue(played.matchesSong(length: 200), "a played copy with no length known is kept as before")
        XCTAssertFalse(fetched.matchesSong(length: 200), "a fetched file needs the page's length")
        played.notePosition(10, duration: 203)
        fetched.notePosition(0, duration: 203)
        XCTAssertTrue(fetched.matchesSong(length: 200))
        XCTAssertFalse(fetched.matchesSong(length: 30), "an ad's or another song's file")
        XCTAssertFalse(played.matchesSong(length: 190))
    }
}
