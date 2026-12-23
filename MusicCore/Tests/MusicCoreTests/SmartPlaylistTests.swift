import Foundation
import XCTest
@testable import MusicCore

/// Smart playlists: each rule, each order, the limit, blocked songs, saving, backups and files
/// saved before a rule existed.
final class SmartPlaylistTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func song(_ id: String, _ artist: String = "Amy", title: String? = nil) -> MediaItem {
        MediaItem(kind: .song, title: title ?? "Song \(id)", artist: artist, videoId: id)
    }
    private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    /// Liked: a (newest), b, c, d. Played: a 3× (last 2 days ago), b once 40 days ago, e (not liked) 2× today.
    private func library() -> LocalLibrary {
        var library = LocalLibrary()
        library.liked = [song("a", title: "Zebra"), song("b", "Bo feat. Amy"), song("c", "Cy"), song("d", "Dee", title: "Apple")]
        library.history = [
            Play(item: song("e", "Eve"), at: ago(0.1)), Play(item: song("e", "Eve"), at: ago(0.2)),
            Play(item: song("a"), at: ago(2)), Play(item: song("a"), at: ago(5)), Play(item: song("a"), at: ago(9)),
            Play(item: song("b", "Bo feat. Amy"), at: ago(40)),
        ]
        library.playlists = [LocalPlaylist(name: "Mine", items: [song("f", "Fay"), song("a")], updated: now)]
        return library
    }

    private func ids(_ smart: SmartPlaylist, _ library: LocalLibrary? = nil) -> [String] {
        (library ?? self.library()).songs(of: smart, now: now).compactMap(\.videoId)
    }

    func testSourcesAndOrders() {
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .newest)), ["a", "b", "c", "d"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .mostPlayed)), ["a", "b", "c", "d"], "ties keep Liked's order")
        XCTAssertEqual(ids(SmartPlaylist(name: "x", source: .played, order: .mostPlayed)), ["a", "e", "b"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", source: .played, order: .recentlyPlayed)), ["e", "a", "b"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .leastRecentlyPlayed)), ["c", "d", "b", "a"], "never played first")
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .title)), ["d", "b", "c", "a"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", source: .everything, order: .newest)), ["a", "b", "c", "d", "f", "e"])
    }

    func testRulesAndLimit() {
        XCTAssertEqual(ids(SmartPlaylist(name: "x", artist: " amy ", order: .newest)), ["a", "b"], "credited artists count")
        XCTAssertEqual(ids(SmartPlaylist(name: "x", playedWithinDays: 30, order: .newest)), ["a"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", notPlayedForDays: 30, order: .newest)), ["b", "c", "d"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", source: .played, minimumPlays: 2, order: .newest)), ["e", "a"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .newest, limit: 2)), ["a", "b"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", titleContains: " ZEB ", order: .newest)), ["a"], "any case")
        XCTAssertEqual(library().songs(of: SmartPlaylist(name: "x", downloadedOnly: true, order: .newest), now: now,
                                       isDownloaded: { ["b", "d"].contains($0) }).compactMap(\.videoId), ["b", "d"])
        XCTAssertEqual(ids(SmartPlaylist(name: "x", downloadedOnly: true, order: .newest)), ["a", "b", "c", "d"], "no answer: every song")
        var hidden = library()
        hidden.toggleHidden(song("a"))
        XCTAssertEqual(ids(SmartPlaylist(name: "x", order: .newest), hidden), ["b", "c", "d"])
    }

    func testFoundByLibrarySearch() {
        var library = self.library()
        library.addSmartPlaylist(SmartPlaylist(name: "Deep cuts"))
        XCTAssertEqual(library.search("deep").smartPlaylists.map(\.name), ["Deep cuts"])
        XCTAssertFalse(library.search("deep").isEmpty)
        XCTAssertTrue(library.search("zzz").smartPlaylists.isEmpty)
    }

    func testSummary() {
        let smart = SmartPlaylist(name: "x", artist: "Amy", notPlayedForDays: 30, minimumPlays: 2, order: .mostPlayed, limit: 50)
        XCTAssertEqual(smart.summary, "Liked songs · by Amy · not played in 30 days · 2+ plays · most played · up to 50")
        XCTAssertEqual(SmartPlaylist(name: "x", source: .played, order: .title, limit: nil).summary, "Songs played lately · title · no limit")
        XCTAssertEqual(SmartPlaylist(name: "x", titleContains: "love", downloadedOnly: true, limit: 25).summary,
                       "Liked songs · title has \"love\" · downloaded · most played · up to 25")
    }

    func testLengthRules() {
        var library = LocalLibrary()
        func timed(_ id: String, _ seconds: Double?) -> MediaItem {
            MediaItem(kind: .song, title: id, artist: "Amy", videoId: id, duration: seconds)
        }
        library.liked = [timed("short", 179), timed("three", 180), timed("five", 300), timed("long", 1200), timed("unknown", nil)]
        func rule(_ low: Int?, _ high: Int?) -> SmartPlaylist {
            SmartPlaylist(name: "x", minimumMinutes: low, maximumMinutes: high, order: .newest)
        }
        XCTAssertEqual(ids(rule(3, nil), library), ["three", "five", "long"])
        XCTAssertEqual(ids(rule(nil, 3), library), ["short"])
        XCTAssertEqual(ids(rule(3, 5), library), ["three"])
        XCTAssertEqual(ids(rule(nil, nil), library).count, 5)
        XCTAssertEqual(rule(3, 5).summary, "Liked songs · 3 min or longer · under 5 min · newest first · up to 50")
    }

    func testLeavesOutSongsSkippedOften() {
        var library = self.library()
        library.skips = (1...3).map { Play(item: song("c", "Cy"), at: ago(Double($0))) } + [Play(item: song("d", "Dee"), at: ago(1))]
        let smart = SmartPlaylist(name: "x", leavesOutSkipped: true, order: .newest)
        XCTAssertEqual(ids(smart, library), ["a", "b", "d"])
        XCTAssertTrue(smart.summary.contains("not skipped often"))
    }

    func testSavingMergingAndOlderFiles() throws {
        var mine = LocalLibrary()
        let id = mine.addSmartPlaylist(SmartPlaylist(name: "  "))
        XCTAssertEqual(mine.smartPlaylists.first?.name, "Smart playlist")
        var edited = try XCTUnwrap(mine.smartPlaylists.first)
        edited.name = "Deep cuts"
        mine.addSmartPlaylist(edited)
        XCTAssertEqual(mine.smartPlaylists.map(\.name), ["Deep cuts"], "same id replaces")
        var other = LocalLibrary()
        other.addSmartPlaylist(edited)
        other.addSmartPlaylist(SmartPlaylist(name: "Other"))
        _ = mine.merge(other, now: now)
        XCTAssertEqual(mine.smartPlaylists.map(\.name), ["Deep cuts", "Other"])
        let copy = edited.copy()
        XCTAssertNotEqual(copy.id, edited.id)
        XCTAssertEqual(copy.name, "Deep cuts copy")
        XCTAssertEqual(copy.order, edited.order)
        XCTAssertEqual(mine.smartPlaylist(id)?.name, "Deep cuts")
        mine.deleteSmartPlaylist(id)
        XCTAssertNil(mine.smartPlaylist(id))
        XCTAssertEqual(mine.smartPlaylists.map(\.name), ["Other"])

        let data = try JSONEncoder().encode(mine)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: data).smartPlaylists, mine.smartPlaylists)
        let old = Data(#"{"id":"\#(UUID().uuidString)","name":"Old","source":"Someday"}"#.utf8)
        let decoded = try JSONDecoder().decode(SmartPlaylist.self, from: old)
        XCTAssertEqual(decoded.name, "Old")
        XCTAssertEqual(decoded.source, .liked, "an unknown source takes the default")
        XCTAssertEqual(decoded.order, .mostPlayed)
        XCTAssertNil(decoded.limit)
        XCTAssertEqual(decoded.titleContains, "")
        XCTAssertFalse(decoded.downloadedOnly)
        XCTAssertNil(decoded.minimumMinutes)
        XCTAssertNil(decoded.maximumMinutes)
        XCTAssertFalse(decoded.leavesOutSkipped)
    }
}
