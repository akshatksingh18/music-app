import Foundation
import XCTest
@testable import MusicCore

/// A playlist's Insights page, and the artist chips it shares with Liked songs.
final class PlaylistInsightsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func song(_ id: String, _ artist: String, minutes: Double? = nil) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, duration: minutes.map { $0 * 60 })
    }

    func testCountsOnlyThePlaylistsSongs() {
        let list = [song("a", "Amy", minutes: 4), song("b", "Bo"), song("c", "Amy & Cy"), song("d", "Dee"), song("a", "Amy")]
        var library = LocalLibrary()
        library.history = [
            Play(item: song("b", "Bo"), at: now),
            Play(item: song("z", "Zed", minutes: 9), at: now),
            Play(item: song("a", "Amy", minutes: 4), at: now.addingTimeInterval(-60)),
            Play(item: song("a", "Amy", minutes: 4), at: now.addingTimeInterval(-900)),
            Play(item: song("c", "Amy & Cy", minutes: 3), at: now.addingTimeInterval(-9000)),
        ]
        let insights = PlaylistInsights(of: list, in: library)
        XCTAssertEqual(insights.plays, 4)
        XCTAssertEqual(insights.minutes, 15, "4 + 4 + 3 and 3.5 for the unknown length, rounded")
        XCTAssertEqual(insights.lastPlayed, now)
        XCTAssertEqual(insights.topSongs.map(\.item.videoId), ["a", "b", "c"])
        XCTAssertEqual(insights.topSongs.map(\.plays), [2, 1, 1])
        XCTAssertEqual(insights.artists.map(\.name), ["Amy", "Bo", "Dee"])
        XCTAssertEqual(insights.artists.map(\.share), [0.5, 0.25, 0.25], "a song listed twice counts once")
        XCTAssertEqual(insights.neverPlayed.map(\.videoId), ["d"])
    }

    func testEmptyPlaylist() {
        let insights = PlaylistInsights(of: [], in: LocalLibrary())
        XCTAssertEqual(insights.plays, 0)
        XCTAssertNil(insights.lastPlayed)
        XCTAssertTrue(insights.artists.isEmpty)
        XCTAssertTrue(insights.neverPlayed.isEmpty)
    }

    func testArtistChipsAndTheirSongs() {
        let list = [song("1", "Bo"), song("2", "Amy"), song("3", "Amy"), song("4", "Amy feat. Bo"), song("5", "Bo"), song("6", "Cy")]
        XCTAssertEqual(LocalLibrary.artistChips(for: list), ["Amy"], "Bo leads only two")
        XCTAssertEqual(LocalLibrary.artistChips(for: list, minimum: 2), ["Amy", "Bo"])
        XCTAssertEqual(LocalLibrary.songs(in: list, byArtist: "Bo").map(\.videoId), ["1", "4", "5"], "features count")
    }
}
