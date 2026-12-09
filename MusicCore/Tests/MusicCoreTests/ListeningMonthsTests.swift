import Foundation
import XCTest
@testable import MusicCore

/// Months of listening kept after the 90 days of history (synthetic plays, UTC calendar).
final class ListeningMonthsTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    private func play(_ id: String, _ artist: String, _ at: Date, seconds: Double = 180) -> Play {
        Play(item: MediaItem(kind: .song, title: id, artist: artist, videoId: id, duration: seconds), at: at)
    }

    func testArchiveFoldsPlaysIntoTheirMonths() {
        var library = LocalLibrary()
        library.archive([play("a", "Adele", date(2026, 5, 3)), play("a", "Adele", date(2026, 5, 9)),
                         play("b", "Beyoncé & Jay-Z", date(2026, 5, 9)), play("c", "Coldplay", date(2026, 4, 30))],
                        calendar: calendar)
        library.archive([play("b", "Beyoncé", date(2026, 5, 20)), play("b", "Beyoncé", date(2026, 5, 21))], calendar: calendar)
        XCTAssertEqual(library.months.map(\.month), ["2026-05", "2026-04"])
        let may = library.months[0]
        XCTAssertEqual(may.plays, 5)
        XCTAssertEqual(may.minutes, 15)
        XCTAssertEqual(may.songs.map { $0.item.videoId }, ["b", "a"])
        XCTAssertEqual(may.songs.map(\.plays), [3, 2])
        XCTAssertEqual(may.artists.first?.name, "Beyoncé", "the first credited artist")
        XCTAssertEqual(may.artists.first?.plays, 3)
    }

    func testListeningMonthsJoinTheArchiveAndTheHistory() {
        var library = LocalLibrary()
        library.archive([play("a", "Adele", date(2026, 9, 2))], calendar: calendar)
        library.history = [play("x", "Adele", date(2026, 11, 2)), play("a", "Adele", date(2026, 9, 28))]
        let months = library.listeningMonths(calendar: calendar)
        XCTAssertEqual(months.map(\.month), ["2026-11", "2026-09"])
        XCTAssertEqual(months[1].plays, 2)
        XCTAssertEqual(months[1].songs.first?.plays, 2)
        XCTAssertEqual(library.months.first?.plays, 1, "showing months changes nothing stored")
    }

    func testRecordPlayArchivesWhatLeavesTheHistoryAndClearForgetsIt() {
        var library = LocalLibrary()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        library.recordPlay(MediaItem(kind: .song, title: "Old", videoId: "old"), at: start)
        library.recordPlay(MediaItem(kind: .song, title: "New", videoId: "new"),
                           at: start.addingTimeInterval(Double(LocalLibrary.historyDays + 1) * 86_400))
        XCTAssertEqual(library.history.map { $0.item.videoId }, ["new"])
        XCTAssertEqual(library.months.reduce(0) { $0 + $1.plays }, 1)
        library.clearHistory()
        XCTAssertTrue(library.months.isEmpty)
    }

    func testMergeKeepsTheFullerCopyOfEachMonth() {
        var mine = LocalLibrary()
        mine.archive([play("a", "Adele", date(2026, 5, 3))], calendar: calendar)
        var other = LocalLibrary()
        other.archive([play("a", "Adele", date(2026, 5, 3)), play("b", "Adele", date(2026, 5, 4)),
                       play("c", "Adele", date(2026, 3, 4))], calendar: calendar)
        _ = mine.merge(other, now: date(2026, 12, 1))
        XCTAssertEqual(mine.months.map(\.month), ["2026-05", "2026-03"])
        XCTAssertEqual(mine.months[0].plays, 2)
    }
}
