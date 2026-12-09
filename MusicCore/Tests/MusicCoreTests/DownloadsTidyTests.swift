import Foundation
import XCTest
@testable import MusicCore

/// Downloads' storage view: space per list and the songs not played in 90 days.
final class DownloadsTidyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func song(_ id: String, mb: Int, savedDaysAgo: Double, playedDaysAgo: Double? = nil) -> SavedSong {
        var song = SavedSong(videoId: id, title: id, artist: "Artist", duration: 200, bytes: mb * 1_000_000,
                             fileName: "\(id).caf", savedAt: now.addingTimeInterval(-savedDaysAgo * 86_400))
        if let playedDaysAgo { song.lastPlayedAt = now.addingTimeInterval(-playedDaysAgo * 86_400) }
        return song
    }

    func testUnplayedForNinetyDaysOldestFirstLeavingTheSongPlaying() {
        var library = OfflineLibrary()
        library.add(song("old", mb: 4, savedDaysAgo: 200, playedDaysAgo: 150))
        library.add(song("older", mb: 4, savedDaysAgo: 300, playedDaysAgo: 250))
        library.add(song("played", mb: 4, savedDaysAgo: 200, playedDaysAgo: 5))
        library.add(song("new", mb: 4, savedDaysAgo: 10))
        library.add(song("playing", mb: 4, savedDaysAgo: 400, playedDaysAgo: 400))
        let cutoff = now.addingTimeInterval(-Double(OfflineLibrary.unplayedDays) * 86_400)
        XCTAssertEqual(library.unplayed(since: cutoff, keeping: "playing").map(\.videoId), ["older", "old"])
        XCTAssertEqual(library.unplayed(since: cutoff).count, 3)
    }

    func testUsageCountsOnlySongsOnThePhone() {
        var library = OfflineLibrary()
        library.add(song("a", mb: 3, savedDaysAgo: 1))
        library.add(song("b", mb: 5, savedDaysAgo: 1))
        let usage = library.usage(of: ["a", "b", "gone"])
        XCTAssertEqual(usage.songs, 2)
        XCTAssertEqual(usage.bytes, 8_000_000)
        XCTAssertEqual(library.usage(of: []).songs, 0)
    }
}
