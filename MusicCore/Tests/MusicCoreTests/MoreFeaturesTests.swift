import Foundation
import XCTest
@testable import MusicCore

/// Word timing, recap, time-of-day mix, bulk library changes and Spotify import (synthetic data).
final class MoreFeaturesTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// 2027-01-10 18:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_799_604_000)
    private let day: TimeInterval = 86_400

    private func song(_ id: String, _ artist: String = "Mira", seconds: TimeInterval = 180) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, duration: seconds)
    }

    private func history(_ plays: [(MediaItem, TimeInterval)]) -> [Play] {
        plays.map { Play(item: $0.0, at: now.addingTimeInterval(-$0.1)) }.sorted { $0.at > $1.at }
    }

    // MARK: Lyrics

    func testWordStampsSplitTextAndFillByWord() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: "[00:01.00]<00:01.00>Hello <00:02.00>world\n[00:04.00]Next"))
        let line = lyrics.lines[0]
        XCTAssertEqual(line.text, "Hello world")
        XCTAssertEqual(line.words.map(\.text), ["Hello ", "world"], "a word keeps the space after it, so words add up to the line")
        XCTAssertEqual(line.words.map(\.time), [1, 2])
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 0.5), 0)
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 2.0), 6.0 / 11, accuracy: 0.001, "Hello sung")
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 3.0), 8.5 / 11, accuracy: 0.001, "half of world")
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 9), 1)
        XCTAssertEqual(lyrics.lines[1].words, [])
        XCTAssertEqual(try XCTUnwrap(SyncedLyrics(lrc: "[00:01.00]I <3 you")).lines[0].text, "I <3 you")
    }

    func testLinesWithoutWordsFillOverMostOfTheGapButNotTooSlowly() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: "[00:00.00]Oh\n[00:02.00]A long line before a break here\n[00:30.00]End"))
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 0.9), 0.5, accuracy: 0.001, "1.8 s of a 2 s gap")
        XCTAssertEqual(lyrics.progress(ofLine: 0, at: 1.9), 1)
        // 31 characters: 2.79 s, not 25 s.
        XCTAssertEqual(lyrics.progress(ofLine: 1, at: 2 + 2.79 / 2), 0.5, accuracy: 0.01)
        XCTAssertEqual(lyrics.progress(ofLine: 2, at: 31), 0.4, accuracy: 0.001, "last line: 2.5 s")
        XCTAssertEqual(lyrics.progress(ofLine: 9, at: 31), 0)
    }

    // MARK: Library

    func testLikeManyAndPlaylistWithItems() {
        var library = LocalLibrary()
        library.toggleLike(song("a"))
        XCTAssertEqual(library.like([song("b"), song("a"), song("c"), song("b"), MediaItem(kind: .album, title: "x")]), 2)
        XCTAssertEqual(library.liked.map(\.videoId), ["b", "c", "a"])
        let id = library.createPlaylist(named: "Road", items: [song("a"), song("b"), song("a")], at: now)
        XCTAssertEqual(library.playlists.first?.id, id)
        XCTAssertEqual(library.playlists.first?.items.map(\.videoId), ["a", "b"])
    }

    // MARK: Mixes and recap

    func testTimeOfDayMixUsesNearbyHours() throws {
        var plays: [(MediaItem, TimeInterval)] = []
        for (index, id) in ["a", "b", "c", "d", "e"].enumerated() {
            plays.append((song(id), day * Double(index + 1)))            // 18:00 on earlier days
        }
        plays.append((song("a"), day * 6))
        plays.append((song("night"), day + 8 * 3600))                       // 10:00: too far
        plays.append((song("old"), 40 * day))                               // outside 30 days
        let mix = try XCTUnwrap(Mixes.forThisTime(history: history(plays), now: now, calendar: calendar))
        XCTAssertEqual(mix.title, "Evening mix")
        XCTAssertEqual(mix.items.map(\.videoId), ["a", "b", "c", "d", "e"])
        XCTAssertNil(Mixes.forThisTime(history: history(Array(plays.prefix(3))), now: now, calendar: calendar))
    }

    func testWeeklyRecapComparesWithTheWeekBefore() {
        let plays = history([
            (song("a", "Mira"), 3600), (song("a", "Mira"), 2 * day), (song("n", "Newcomer"), day),
            (song("b", "Oren"), 8 * day), (song("b", "Oren"), 9 * day), (song("c", "Oren"), 10 * day),
            (song("d", "Newcomer"), 20 * day),
        ])
        let recap = WeeklyRecap(history: plays, now: now, calendar: calendar)
        XCTAssertEqual(recap.plays, 3)
        XCTAssertEqual(recap.minutes, 9)
        XCTAssertEqual(recap.previousMinutes, 9)
        XCTAssertEqual(recap.change, 0)
        XCTAssertEqual(recap.topSong?.item.videoId, "a")
        XCTAssertEqual(recap.topArtist?.name, "Mira")
        XCTAssertEqual(recap.newArtists, ["Mira"], "Newcomer was played 20 days ago")
    }

    // MARK: Spotify

    func testReadsLibraryAndPlaylistFiles() throws {
        var export = SpotifyExport()
        try export.add(json: Data("""
        {"tracks":[{"artist":"Mira Vale","album":"Lights","track":"Night Drive","uri":"spotify:track:1"},
                   {"artist":"","album":"","track":"  "}],
         "albums":[], "artists":[]}
        """.utf8))
        try export.add(json: Data("""
        {"playlists":[
          {"name":"Road","lastModifiedDate":"2026-01-01","items":[
            {"track":{"trackName":"Song A","artistName":"Oren","albumName":"X","trackUri":"spotify:track:2"},"episode":null,"localTrack":null},
            {"track":null,"episode":{"episodeName":"Talk"},"localTrack":null}]},
          {"name":"Empty","items":[]}]}
        """.utf8))
        try export.add(json: Data(#"{"something":"else"}"#.utf8))
        XCTAssertEqual(export.liked, [SpotifyTrack(title: "Night Drive", artist: "Mira Vale", album: "Lights")])
        XCTAssertEqual(export.playlists.map(\.name), ["Road"])
        XCTAssertEqual(export.playlists[0].tracks.map(\.title), ["Song A"])
        XCTAssertEqual(export.trackCount, 2)
        XCTAssertFalse(export.isEmpty)
    }

    func testMatchPrefersSameTitleAndArtist() {
        let track = SpotifyTrack(title: "Night Drive (feat. Oren) - Remastered 2020", artist: "Mira Vale")
        let results = [
            MediaItem(kind: .album, title: "Night Drive", artist: "Mira Vale", browseId: "MPRE"),
            MediaItem(kind: .song, title: "Night Drive", artist: "Someone Else", videoId: "x"),
            MediaItem(kind: .song, title: "Night Drive (Live)", artist: "Mira Vale & Band", videoId: "y"),
            MediaItem(kind: .song, title: "Day Drive", artist: "Mira Vale", videoId: "z"),
        ]
        XCTAssertEqual(SpotifyExport.match(track, in: results)?.videoId, "y")
        XCTAssertEqual(SpotifyExport.match(SpotifyTrack(title: "Night Drive", artist: "Nobody"), in: results)?.videoId, "x")
        XCTAssertNil(SpotifyExport.match(SpotifyTrack(title: "Unknown", artist: "Mira Vale"), in: results))
        XCTAssertEqual(SpotifyExport.normalized("Don't Stop (feat. X) - 2011 Remaster"), "don t stop")
    }
}
