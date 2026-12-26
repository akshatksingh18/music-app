import Foundation
import MusicCore
import XCTest

/// Songs kept in Speed dial, and the history by day.
final class DialSongTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: id, videoId: id) }

    func testKeepsNineAndLetsGo() {
        var library = LocalLibrary()
        for index in 0..<LocalLibrary.dialLimit { XCTAssertTrue(library.toggleDial(song("s\(index)"))) }
        XCTAssertFalse(library.toggleDial(song("one more")), "nine at most")
        XCTAssertTrue(library.toggleDial(song("s0")))
        XCTAssertFalse(library.isInDial("s0"))
        XCTAssertTrue(library.isInDial("s8"))
        XCTAssertFalse(library.isInDial(nil))
    }

    func testKeptSongsLeadTheDialOnce() {
        let now = Date(timeIntervalSince1970: 1_799_604_000)
        let history = ["a", "a", "b", "b"].map { Play(item: song($0), at: now.addingTimeInterval(-600)) }
        let dial = Mixes.speedDial(kept: [song("z"), song("b")], history: history, now: now).compactMap(\.videoId)
        XCTAssertEqual(dial, ["z", "b", "a"])
        let nine = (0..<9).map { song("k\($0)") }
        XCTAssertEqual(Mixes.speedDial(kept: nine, history: history, now: now), nine)
    }

    func testKeptSongsMoveAndLeave() {
        var library = LocalLibrary()
        for id in ["a", "b", "c"] { library.toggleDial(song(id)) }
        library.moveDial(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(library.dialSongs.map(\.videoId), ["b", "c", "a"])
        library.removeDial(at: IndexSet([0, 2, 9]))
        XCTAssertEqual(library.dialSongs.map(\.videoId), ["c"])
    }

    func testSurvivesSavingAndMerging() throws {
        var library = LocalLibrary()
        library.toggleDial(song("a"))
        let data = try JSONEncoder().encode(library)
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: data).isInDial("a"))
        var other = LocalLibrary()
        _ = other.merge(library, now: Date())
        _ = other.merge(library, now: Date())
        XCTAssertEqual(other.dialSongs.map(\.videoId), ["a"])
    }

    func testHistoryFallsIntoDaysWithItsPlaces() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let noon = Date(timeIntervalSince1970: 1_799_582_400)
        let history = [0, 1, 13, 40].map { Play(item: song("h\($0)"), at: noon.addingTimeInterval(-Double($0) * 3_600)) }
        let days = HistoryDay.days(of: history, calendar: calendar)
        XCTAssertEqual(days.map { $0.entries.map(\.id) }, [[0, 1], [2], [3]])
        XCTAssertEqual(days.first?.id, calendar.startOfDay(for: noon))
        XCTAssertTrue(HistoryDay.days(of: []).isEmpty)
        let found = HistoryDay.days(of: history, find: "h13", calendar: calendar)
        XCTAssertEqual(found.map { $0.entries.map(\.id) }, [[2]], "a found play keeps its place in the whole")
    }
}
