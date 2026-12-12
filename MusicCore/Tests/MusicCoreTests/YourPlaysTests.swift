import Foundation
import XCTest
@testable import MusicCore

/// An artist's and an album's plays across the months kept, and Undo for hiding and snoozing.
final class YourPlaysTests: XCTestCase {
    private func song(_ id: String, artist: String, album: String = "", albumId: String? = nil) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, album: album, videoId: id, duration: 180, albumId: albumId)
    }

    private func month(_ key: String, _ plays: [(MediaItem, Int)]) -> MonthSummary {
        var summary = MonthSummary(month: key)
        summary.add(plays.flatMap { item, count in Array(repeating: Play(item: item, at: Date(timeIntervalSince1970: 0)), count: count) })
        return summary
    }

    func testArtistPlaysAddUpAcrossMonths() {
        var library = LocalLibrary()
        let first = song("a1", artist: "Test Band"), second = song("a2", artist: "Test Band & Guest")
        library.months = [month("2026-03", [(first, 4), (song("x", artist: "Other"), 9)]),
                          month("2025-11", [(second, 2), (first, 1)])]
        let listening = library.listening(toArtist: "test band", id: nil)
        XCTAssertEqual(listening.plays, 7)
        XCTAssertEqual(listening.songs.map(\.item.videoId), ["a1", "a2"], "most first; credited counts")
        XCTAssertEqual(listening.songs.first?.plays, 5)
        XCTAssertEqual(listening.firstMonth, "2025-11")
        XCTAssertTrue(library.listening(toArtist: "Nobody", id: nil).isEmpty)
    }

    func testAlbumPlaysMatchByPageOrTitleAndArtist() {
        var library = LocalLibrary()
        library.months = [month("2026-01", [(song("t1", artist: "Band", album: "Record", albumId: "MPREb_x"), 3),
                                            (song("t2", artist: "Band", album: "Record"), 2),
                                            (song("t3", artist: "Someone Else", album: "Record"), 5)])]
        XCTAssertEqual(library.plays(ofAlbum: "Record", artist: "Band", id: "MPREb_x"), 5)
        XCTAssertEqual(library.plays(ofAlbum: "Unknown", artist: "Band", id: nil), 0)
    }

    func testUndoUnhidesAndUnsnoozes() {
        var library = LocalLibrary()
        let item = song("h1", artist: "Band")
        library.toggleHidden(item)
        library.undo(.hid("h1"), at: Date())
        XCTAssertFalse(library.isHidden("h1"))
        library.snooze(item, now: Date())
        library.undo(.snoozed("h1"), at: Date())
        XCTAssertFalse(library.isSnoozed("h1"))
    }
}
