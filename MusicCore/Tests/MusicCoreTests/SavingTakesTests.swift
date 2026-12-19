import Foundation
import MusicCore
import XCTest

/// Songs being saved: the list drops a damaged take alone, and left-over files are found.
final class SavingTakesTests: XCTestCase {
    private func take(_ id: String, _ mime: String, at seconds: Double) -> OfflineTake {
        OfflineTake(videoId: id, take: 1, mime: mime, startedAt: Date(timeIntervalSince1970: seconds))
    }

    func testADamagedTakeDropsAlone() throws {
        let takes = [take("a", "audio/webm", at: 1_000), take("b", "audio/mp4", at: 2_000)]
        var list = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(takes)) as? [Any])
        list.insert(["videoId": "c"], at: 1)
        let data = try JSONSerialization.data(withJSONObject: list)
        XCTAssertEqual(try JSONDecoder().decode(LossyList<OfflineTake>.self, from: data).items, takes)
    }

    func testOnlyTheFullestPlayedCopyOfASongIsJudged() {
        var full = take("a", "audio/webm", at: 1_000), header = take("a", "audio/webm", at: 1_001)
        var other = take("b", "audio/webm", at: 1_002)
        let whole = OfflineTake(videoId: "a", take: OfflineTake.wholeFileBase, mime: "audio/webm", startedAt: Date(timeIntervalSince1970: 1_003))
        full.add(index: 0, box: "ebml", size: 4_000)
        header.add(index: 0, box: "ebml", size: 200)
        other.add(index: 0, box: "ebml", size: 100)
        XCTAssertEqual(OfflineTake.superseded([header, full, other, whole]), [header.id])
        XCTAssertEqual(OfflineTake.superseded([full]), [])
    }

    func testStrayFilesAreThoseNoTakeOwns() {
        let webm = take("a", "audio/webm", at: 1_000), mp4 = take("b", "audio/mp4", at: 2_000)
        let left = take("c", "audio/webm", at: 3_000)
        let names = [webm.fileName, webm.playFileName, mp4.fileName, left.fileName, ".hidden"]
        XCTAssertEqual(OfflineTake.strayFiles(names, takes: [webm, mp4]), [left.fileName])
        XCTAssertEqual(OfflineTake.strayFiles(names, takes: []).count, 4)
        XCTAssertEqual(OfflineTake.strayFiles(names, takes: [], listRead: false), [], "a list not read deletes nothing")
    }
}
