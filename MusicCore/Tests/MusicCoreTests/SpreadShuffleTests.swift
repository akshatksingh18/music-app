import Foundation
import XCTest
@testable import MusicCore

/// Shuffles keep songs by one artist apart.
final class SpreadShuffleTests: XCTestCase {
    private func songs(_ artists: [(String, Int)]) -> [MediaItem] {
        artists.flatMap { artist, count in
            (0..<count).map { MediaItem(kind: .song, title: "\(artist) \($0)", artist: artist, videoId: "\(artist)-\($0)") }
        }
    }

    func testEveryArtistIsSpreadOut() {
        let list = songs([("Alpha", 4), ("Beta", 4), ("Gamma", 4)])
        for seed in 0..<200 {
            var generator = DailyShuffle(seed: UInt64(seed))
            let order = SpreadShuffle.shuffled(list, using: &generator)
            XCTAssertEqual(order.count, list.count)
            XCTAssertEqual(Set(order.compactMap { $0.videoId }), Set(list.compactMap { $0.videoId }), "the same songs, once each")
            XCTAssertEqual(SpreadShuffle.neighbours(order), 0, "seed \(seed)")
        }
    }

    func testUnevenListsKeepTheFewestNeighbours() {
        let list = songs([("Alpha", 10), ("Beta", 3), ("Gamma", 2), ("Delta", 1)])
        for seed in 0..<100 {
            var generator = DailyShuffle(seed: UInt64(seed))
            let order = SpreadShuffle.shuffled(list, using: &generator)
            XCTAssertEqual(order.count, list.count)
            // Alpha has 10 of 16 songs, so at least 3 pairs of Alpha must touch, and no more do.
            XCTAssertEqual(SpreadShuffle.neighbours(order), 3, "seed \(seed)")
        }
    }

    func testFeaturedArtistsCountAsTheMainArtistAndShortListsStillShuffle() {
        let a = MediaItem(kind: .song, title: "One", artist: "Alpha feat. Beta", videoId: "a1")
        let b = MediaItem(kind: .song, title: "Two", artist: "Alpha", videoId: "a2")
        XCTAssertEqual(SpreadShuffle.neighbours([a, b]), 1)
        var generator = DailyShuffle(seed: 7)
        XCTAssertEqual(Set(SpreadShuffle.shuffled([a, b], using: &generator).compactMap { $0.videoId }), ["a1", "a2"])
        XCTAssertEqual(SpreadShuffle.shuffled([]), [])
    }

    func testOrderChangesBetweenSeeds() {
        let list = songs([("Alpha", 5), ("Beta", 5)])
        var first = DailyShuffle(seed: 1)
        var second = DailyShuffle(seed: 2)
        XCTAssertNotEqual(SpreadShuffle.shuffled(list, using: &first), SpreadShuffle.shuffled(list, using: &second))
    }
}
