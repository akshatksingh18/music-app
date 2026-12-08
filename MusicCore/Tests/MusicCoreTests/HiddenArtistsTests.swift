import Foundation
import XCTest
@testable import MusicCore

/// Don't play this artist, and the add-to-playlist checkmark (synthetic data).
final class HiddenArtistsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_799_604_000)

    private func song(_ id: String, by artist: String, artistId: String? = nil) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, artistId: artistId)
    }

    func testAHiddenArtistsSongsAreBlockedByNameOrPage() {
        var library = LocalLibrary()
        XCTAssertTrue(library.toggleHiddenArtist(name: "Mira", id: "UCmira"))
        XCTAssertTrue(library.isBlocked(song("a", by: "Mira")))
        XCTAssertTrue(library.isBlocked(song("b", by: "Renamed", artistId: "UCmira")), "same page")
        XCTAssertTrue(library.isBlocked(song("c", by: "Jon & MIRA")), "one of the credited artists")
        XCTAssertTrue(library.isBlocked(song("d", by: "Jon feat. Mirá")), "case and accents ignored")
        XCTAssertFalse(library.isBlocked(song("e", by: "Miranda")))
        XCTAssertFalse(library.isBlocked(song("f", by: "Jon")))
        XCTAssertEqual(library.playable([song("a", by: "Mira"), song("f", by: "Jon")]).compactMap(\.videoId), ["f"])
        XCTAssertFalse(library.toggleHiddenArtist(name: "mira", id: "UCmira"), "toggles back")
        XCTAssertFalse(library.isBlocked(song("a", by: "Mira")))
        XCTAssertFalse(library.toggleHiddenArtist(name: "  ", id: nil))
    }

    func testDuoNamesMatchWholeAndSubtitlesUseTheirArtistPart() {
        var library = LocalLibrary()
        library.toggleHiddenArtist(name: "Simon & Garfunkel", id: nil)
        XCTAssertTrue(library.isBlocked(song("a", by: "Simon & Garfunkel")))
        XCTAssertFalse(library.isBlocked(song("b", by: "Simon")))
        library.toggleHiddenArtist(name: "Lil Nas X", id: nil)
        XCTAssertTrue(library.isBlocked(song("c", by: "Lil Nas X")))
        let fromSubtitle = MediaItem(kind: .song, title: "T", subtitle: "Lil Nas X • Album • 2:31", videoId: "d")
        XCTAssertTrue(library.isBlocked(fromSubtitle))
        let albumNamedLikeArtist = MediaItem(kind: .song, title: "T", subtitle: "Jon • Lil Nas X", videoId: "e")
        XCTAssertFalse(library.isBlocked(albumNamedLikeArtist), "only the artist part of a subtitle counts")
    }

    func testHiddenArtistsSurviveSavingAndMergeFromABackup() throws {
        var phone = LocalLibrary()
        phone.toggleHiddenArtist(name: "Mira", id: nil)
        let reread = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(phone))
        XCTAssertEqual(reread.hiddenArtists.map(\.title), ["Mira"])
        let older = try JSONDecoder().decode(LocalLibrary.self, from: Data("{}".utf8))
        XCTAssertTrue(older.hiddenArtists.isEmpty)
        var backup = LocalLibrary()
        backup.toggleHiddenArtist(name: "MIRA", id: nil)
        backup.toggleHiddenArtist(name: "Jon", id: "UCjon")
        _ = phone.merge(backup, now: now)
        XCTAssertEqual(phone.hiddenArtists.map(\.title), ["Mira", "Jon"])
    }

    func testThePlaylistCheckmarkAddsAndRemoves() {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Runs", items: [song("a", by: "Mira")], at: now)
        XCTAssertTrue(library.playlist(id, contains: "a"))
        XCTAssertFalse(library.playlist(id, contains: "b"))
        XCTAssertFalse(library.playlist(id, contains: nil))
        library.remove("a", fromPlaylist: id, at: now)
        XCTAssertFalse(library.playlist(id, contains: "a"))
        library.add(song("b", by: "Jon"), toPlaylist: id, at: now)
        XCTAssertTrue(library.playlist(id, contains: "b"))
    }
}

extension HiddenArtistsTests {
    func testTheMainArtistIsTheFirstCreditedOne() {
        XCTAssertEqual(LocalLibrary.mainArtist(of: song("a", by: "Jon feat. Mira")), "Jon")
        XCTAssertEqual(LocalLibrary.mainArtist(of: MediaItem(kind: .song, title: "T", subtitle: "Mira & Jon • Album")), "Mira")
        XCTAssertEqual(LocalLibrary.mainArtist(of: MediaItem(kind: .artist, title: "Simon & Garfunkel")), "Simon & Garfunkel")
        XCTAssertEqual(LocalLibrary.mainArtist(of: MediaItem(kind: .song, title: "T")), "")
    }
}
