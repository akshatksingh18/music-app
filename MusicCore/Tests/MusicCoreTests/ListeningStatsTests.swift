import Foundation
import XCTest
@testable import MusicCore

final class ListeningStatsTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2027-01-10 18:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_799_604_000)
    private let day: TimeInterval = 86_400

    private func song(_ id: String, _ artist: String, seconds: TimeInterval? = 180) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, duration: seconds)
    }

    /// Newest first, as LocalLibrary keeps it.
    private func history(_ plays: [(MediaItem, TimeInterval)]) -> [Play] {
        plays.map { Play(item: $0.0, at: now.addingTimeInterval(-$0.1)) }.sorted { $0.at > $1.at }
    }

    func testWeekCountsMinutesTopsAndDays() {
        let plays = history([
            (song("a", "Mira"), 600), (song("a", "Mira"), 4_000), (song("b", "Mira", seconds: nil), 8_000),
            (song("c", "Oren"), 2 * day), (song("a", "Mira"), 3 * day), (song("d", "Oren"), 20 * day),
        ])
        let stats = ListeningStats(history: plays, days: 7, now: now, calendar: calendar)
        XCTAssertEqual(stats.plays, 5, "the play 20 days ago is outside the week")
        XCTAssertEqual(stats.minutes, Int(((180.0 * 4 + ListeningStats.assumedSeconds) / 60).rounded()))
        XCTAssertEqual(stats.topSongs.first?.item.videoId, "a")
        XCTAssertEqual(stats.topSongs.first?.plays, 3)
        XCTAssertEqual(stats.topArtists.first?.name, "Mira")
        XCTAssertEqual(stats.artistCount, 2)
        XCTAssertEqual(stats.days.count, 7)
        XCTAssertEqual(stats.days.last?.plays, 3)
        XCTAssertEqual(stats.days.map(\.plays).reduce(0, +), 5)
        XCTAssertEqual(stats.busiestHour, 18, "two plays at 18:00 on earlier days")
    }

    func testTopSourcesCountWhereSongsPlayedFrom() {
        var library = LocalLibrary()
        library.recordPlay(song("f", "Oren"), at: now.addingTimeInterval(-40 * day), from: "Old mix")
        library.recordPlay(song("a", "Mira"), at: now.addingTimeInterval(-5 * day), from: "Road trip")
        library.recordPlay(song("b", "Mira"), at: now.addingTimeInterval(-4 * day), from: "Liked songs")
        library.recordPlay(song("c", "Oren"), at: now.addingTimeInterval(-3 * day), from: "Road trip")
        library.recordPlay(song("d", "Oren"), at: now.addingTimeInterval(-2 * day), from: " Liked songs ")
        library.recordPlay(song("e", "Oren"), at: now.addingTimeInterval(-day))
        let stats = ListeningStats(history: library.history, days: 7, now: now, calendar: calendar)
        XCTAssertEqual(stats.topSources, [SourcePlays(name: "Liked songs", plays: 2), SourcePlays(name: "Road trip", plays: 2)],
                       "a tie goes to the more recent; no source and older plays left out")
        XCTAssertNil(library.history.first?.from)
        XCTAssertEqual(library.history.last?.from, "Old mix")
    }

    func testStreakCountsDaysInARowUpToTodayOrYesterday() {
        let streakNow = history([(song("a", "M"), 60), (song("a", "M"), day), (song("a", "M"), 2 * day), (song("a", "M"), 4 * day)])
        XCTAssertEqual(ListeningStats(history: streakNow, days: 7, now: now, calendar: calendar).streak, 3)
        let fromYesterday = history([(song("a", "M"), day), (song("a", "M"), 2 * day)])
        XCTAssertEqual(ListeningStats(history: fromYesterday, days: 7, now: now, calendar: calendar).streak, 2)
        let broken = history([(song("a", "M"), 2 * day)])
        XCTAssertEqual(ListeningStats(history: broken, days: 7, now: now, calendar: calendar).streak, 0)
    }

    func testMixes() {
        let plays = history([
            (song("a", "Mira"), 100), (song("a", "Mira"), 200), (song("b", "Oren"), 300), (song("b", "Oren"), 400),
            (song("b", "Oren"), 500), (song("c", "Mira"), 600),
            (song("old", "Lune"), 20 * day), (song("old", "Lune"), 21 * day), (song("a", "Mira"), 22 * day),
        ])
        XCTAssertEqual(Mixes.onRepeat(history: plays, now: now).map(\.videoId), ["a", "b", "old"], "ties keep the newest first")
        XCTAssertEqual(Mixes.rediscover(history: plays, now: now).map(\.videoId), ["old"], "a was played recently")
        let radios = Mixes.artistRadios(history: plays, now: now)
        XCTAssertEqual(radios.map(\.title), ["Mira mix", "Oren mix", "Lune mix"])
        XCTAssertEqual(radios.first?.playlistId, "RDAMVMa")
        XCTAssertEqual(radios.first?.videoId, "a")
        XCTAssertEqual(Mixes.recentlyPlayed(history: plays).map(\.videoId), ["a", "b", "c", "old"])
    }
}
