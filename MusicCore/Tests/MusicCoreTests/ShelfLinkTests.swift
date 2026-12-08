import Foundation
import XCTest
@testable import MusicCore

/// Shelves' "More" links (see-all pages), from the anonymous artist, mood and home fixtures.
final class ShelfLinkTests: XCTestCase {
    private func shelves(_ name: String) throws -> [Shelf] {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return CatalogParser.shelves(in: try CatalogParser.object(from: Data(contentsOf: url)))
    }

    func testArtistShelvesLinkToDiscographyListsAndSubPages() throws {
        let byTitle = Dictionary(try shelves("artist").map { ($0.title, $0) }, uniquingKeysWith: { first, _ in first })
        let albums = try XCTUnwrap(byTitle["Albums"]?.more)
        XCTAssertEqual(albums.browseId, "MPADUCIaFw5VBEK8qaW6nRpx_qnw")
        XCTAssertEqual(albums.pageType, "MUSIC_PAGE_TYPE_ARTIST_DISCOGRAPHY")
        XCTAssertNotNil(albums.params)
        XCTAssertFalse(albums.isList)
        XCTAssertFalse(albums.isArtist)
        let videos = try XCTUnwrap(byTitle["Videos"]?.more)
        XCTAssertTrue(videos.isList)
        let playlists = try XCTUnwrap(byTitle["Playlists by Coldplay"]?.more)
        XCTAssertFalse(playlists.isArtist, "an artist link with params is a list page, not the artist again")
        XCTAssertNil(byTitle["Fans might also like"]?.more)
    }

    func testMoodShelvesLinkAndHomeSampleShelvesDoNot() throws {
        let moods = try shelves("mood-category")
        XCTAssertFalse(moods.isEmpty)
        for shelf in moods {
            XCTAssertEqual(shelf.more?.browseId, "FEmusic_moods_and_genres_category")
            XCTAssertNotNil(shelf.more?.params)
        }
        XCTAssertTrue(try shelves("home").allSatisfy { $0.more == nil })
    }

    func testShelvesSavedWithoutLinksStillRead() throws {
        let saved = #"{"title":"Old","items":[],"style":"cards"}"#
        let shelf = try JSONDecoder().decode(Shelf.self, from: Data(saved.utf8))
        XCTAssertNil(shelf.more)
        XCTAssertTrue(ShelfLink(browseId: "UCx", pageType: "MUSIC_PAGE_TYPE_ARTIST").isArtist)
    }
}
