import Foundation
import XCTest
@testable import MusicCore

/// Forgotten favourites and an artist's liked songs (synthetic songs, UTC calendar).
final class LikedMixesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func song(_ id: String, artist: String = "Someone", artistId: String? = nil) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: artist, videoId: id, artistId: artistId)
    }

    func testForgottenLeavesOutNewLikesAndSongsPlayedLately() {
        let liked = (0..<30).map { song("s\($0)") }
        let history = [Play(item: song("s25"), at: now.addingTimeInterval(-5 * 86_400)),
                       Play(item: song("s26"), at: now.addingTimeInterval(-60 * 86_400))]
        let mix = Mixes.forgotten(liked: liked, history: history, now: now, calendar: calendar)
        let ids = Set(mix.compactMap(\.videoId))
        XCTAssertEqual(ids, Set((20..<30).map { "s\($0)" }).subtracting(["s25"]))
        XCTAssertEqual(mix, Mixes.forgotten(liked: liked, history: history, now: now.addingTimeInterval(60), calendar: calendar),
                       "the same day keeps the same order")
        XCTAssertTrue(Mixes.forgotten(liked: Array(liked.prefix(20)), history: [], now: now, calendar: calendar).isEmpty)
    }

    func testForgottenOrderChangesWithTheDay() {
        let liked = (0..<60).map { song("s\($0)") }
        let today = Mixes.forgotten(liked: liked, history: [], now: now, calendar: calendar)
        let tomorrow = Mixes.forgotten(liked: liked, history: [], now: now.addingTimeInterval(86_400), calendar: calendar)
        XCTAssertEqual(Set(today), Set(tomorrow))
        XCTAssertNotEqual(today, tomorrow)
    }

    func testLikedSongsByArtistMatchPageOrCreditedName() {
        var library = LocalLibrary()
        library.liked = [song("a", artist: "Beyoncé"), song("b", artist: "Jay-Z & Beyonce"),
                         song("c", artist: "Other", artistId: "UC1"), song("d", artist: "Beyoncé Tribute Band")]
        XCTAssertEqual(library.likedSongs(byArtist: "beyonce", id: nil).compactMap(\.videoId), ["a", "b"])
        XCTAssertEqual(library.likedSongs(byArtist: "Nobody", id: "UC1").compactMap(\.videoId), ["c"])
        XCTAssertTrue(library.likedSongs(byArtist: " ", id: nil).isEmpty)
    }

    func testLikedArtistsMostLikedFirst() {
        var library = LocalLibrary()
        library.liked = [song("a", artist: "Beyoncé"), song("b", artist: "beyonce & Jay-Z"), song("c", artist: "Adele"),
                         song("d", artist: "Coldplay"), song("e", artist: "")]
        let artists = library.likedArtists
        XCTAssertEqual(artists.map { $0.name }, ["Beyoncé", "Adele", "Coldplay"])
        XCTAssertEqual(artists.map { $0.songs }, [2, 1, 1])
    }
}
