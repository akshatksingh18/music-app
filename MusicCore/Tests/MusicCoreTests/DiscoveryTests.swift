import Foundation
import XCTest
@testable import MusicCore

/// New releases from followed artists, playlist suggestions, follows and history removal.
final class DiscoveryTests: XCTestCase {
    private func fixture(_ name: String) throws -> Any {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try CatalogParser.object(from: Data(contentsOf: url))
    }

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Mira", videoId: id, duration: 180)
    }

    func testReleaseYearComesFromTheSubtitle() {
        XCTAssertEqual(Releases.year(of: MediaItem(kind: .album, title: "A", subtitle: "2024")), 2024)
        XCTAssertEqual(Releases.year(of: MediaItem(kind: .album, title: "A", subtitle: "Single • 2025")), 2025)
        XCTAssertNil(Releases.year(of: MediaItem(kind: .album, title: "A", subtitle: "Mira • 12 songs")))
    }

    func testReleasesAreNewOnceAfterTheFirstLook() {
        let one = MediaItem(kind: .album, title: "One", browseId: "1"), two = MediaItem(kind: .album, title: "Two", browseId: "2")
        XCTAssertTrue(Releases.unseen([one], seen: []).isEmpty, "nothing is new on the first look")
        let seen = Releases.seen([one], before: [])
        XCTAssertEqual(Releases.unseen([two, one], seen: seen), [two])
        XCTAssertEqual(Releases.seen([two], before: seen), ["2", "1"], "one missing from a load stays seen")
    }

    func testRecentReleasesFromAnArtistPageNewestFirstEachOnce() throws {
        let page = try XCTUnwrap(CatalogParser.artist(in: try fixture("artist")))
        let newest = Releases.recent(from: [page], since: 2025)
        XCTAssertEqual(newest.map(\.title), ["Ma Meilleure Ennemie ft. Coldplay"])
        XCTAssertEqual(newest.first?.artist, "Coldplay")
        XCTAssertNotNil(newest.first?.browseId)
        XCTAssertTrue(newest.allSatisfy { $0.subtitle.contains("Coldplay") && Releases.year(of: $0) == 2025 }, "a release says whose it is, and its year")

        let since2024 = Releases.recent(from: [page], since: 2024)
        XCTAssertEqual(Array(since2024.map(\.title).prefix(3)), ["Ma Meilleure Ennemie ft. Coldplay", "Moon Music (Full Moon Edition)", "Moon Music"])
        XCTAssertTrue(since2024.allSatisfy { $0.kind == .album })

        let since2021 = Releases.recent(from: [page, page], since: 2021, limit: 100)
        XCTAssertEqual(since2021.filter { $0.title == "My Universe" }.count, 1, "the same release twice, or on two pages, shows once")
    }

    func testSeedsFavourTheNewestSongsAndSpreadOverTheRest() {
        let songs = (0..<10).map { song("s\($0)") }
        XCTAssertEqual(PlaylistSuggestions.seeds(songs).compactMap(\.videoId), ["s9", "s5", "s0"])
        XCTAssertEqual(PlaylistSuggestions.seeds(Array(songs.prefix(2))).compactMap(\.videoId), ["s1", "s0"])
        XCTAssertEqual(PlaylistSuggestions.seeds([]), [])
    }

    func testSuggestionsTakeRadiosInTurnWithoutPlaylistSongsOrRepeats() {
        let radios = [[song("a"), song("b"), song("c")], [song("b"), song("d")], [song("x")]]
        let picked = PlaylistSuggestions.pick(from: radios, excluding: ["a", "x"], limit: 10)
        XCTAssertEqual(picked.compactMap(\.videoId), ["b", "d", "c"], "second songs of each radio come before third ones")
        XCTAssertEqual(PlaylistSuggestions.pick(from: radios, excluding: [], limit: 2).compactMap(\.videoId), ["a", "b"])
    }

    func testFollowingArtistsAndRemovingHistory() {
        var library = LocalLibrary()
        let artist = MediaItem(kind: .unknown, title: "Mira", browseId: "UCmira")
        XCTAssertTrue(library.toggleFollow(artist))
        XCTAssertTrue(library.isFollowing("UCmira"))
        XCTAssertEqual(library.followed.first?.kind, .artist)
        XCTAssertFalse(library.toggleFollow(MediaItem(kind: .artist, title: "No page")), "an artist without a page cannot be followed")
        XCTAssertFalse(library.toggleFollow(artist))
        XCTAssertFalse(library.isFollowing("UCmira"))

        let now = Date(timeIntervalSince1970: 1_799_604_000)
        library.history = ["a", "b", "c"].enumerated().map { Play(item: song($0.element), at: now.addingTimeInterval(-Double($0.offset) * 100)) }
        library.removePlays(at: [1])
        XCTAssertEqual(library.history.compactMap(\.item.videoId), ["a", "c"])
        library.clearHistory()
        XCTAssertTrue(library.history.isEmpty)

        var backup = LocalLibrary()
        backup.followed = [MediaItem(kind: .artist, title: "Lune", browseId: "UClune")]
        _ = library.merge(backup, now: now)
        XCTAssertEqual(library.followed.compactMap(\.browseId), ["UClune"])
    }
}
