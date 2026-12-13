import XCTest
@testable import MusicCore

/// The listening receipt: numbered top songs with plays, at most ten, totals, nothing when empty.
final class ListeningReceiptTests: XCTestCase {
    func testLinesAndTotals() throws {
        let songs = (1...12).map { SongPlays(item: MediaItem(kind: .song, title: "Song \($0)", artist: $0 == 2 ? "" : "Amy", videoId: "v\($0)"), plays: 20 - $0) }
        let text = try XCTUnwrap(ListeningReceipt.text(period: "Last 7 days", lines: ListeningReceipt.lines(songs), plays: 150, minutes: 480))
        let rows = text.split(separator: "\n").map(String.init)
        XCTAssertEqual(Array(rows.prefix(3)), ["LISTENING RECEIPT", "LAST 7 DAYS", ListeningReceipt.rule])
        XCTAssertEqual(rows[3], "01 Song 1 - Amy")
        XCTAssertEqual(rows[4], "   x19")
        XCTAssertEqual(rows[5], "02 Song 2", "no artist, no dash")
        XCTAssertTrue(text.contains("10 Song 10 - Amy"))
        XCTAssertFalse(text.contains("Song 11"), "ten lines at most")
        XCTAssertEqual(Array(rows.suffix(3)), ["PLAYS 150", "MINUTES 480", "THANK YOU FOR LISTENING"])
    }

    func testNothingPlayed() {
        XCTAssertNil(ListeningReceipt.text(period: "May", lines: [], plays: 0, minutes: 0))
        XCTAssertNil(ListeningReceipt.text(period: "May", lines: [.init(title: "A", artist: nil, plays: 1)], plays: 0, minutes: 0))
    }
}
