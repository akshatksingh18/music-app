import Foundation
import XCTest
@testable import MusicCore

/// Album, playlist and artist pages, lyrics and suggestions (anonymous responses, menus and
/// tracking removed; lyrics and descriptions replaced with placeholder text).
final class PagesParserTests: XCTestCase {
    private func fixture(_ name: String) throws -> Any {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try CatalogParser.object(from: Data(contentsOf: url))
    }

    func testAlbumPageHasHeaderAndTracksFilledFromIt() throws {
        let page = try XCTUnwrap(CatalogParser.collection(in: try fixture("album")))
        XCTAssertEqual(page.kind, .album)
        XCTAssertEqual(page.title, "Parachutes")
        XCTAssertEqual(page.subtitle, "Album • 2000")
        XCTAssertEqual(page.artist, "Coldplay")
        XCTAssertEqual(page.artistId, "UCIaFw5VBEK8qaW6nRpx_qnw")
        XCTAssertEqual(page.detail, "10 songs • 42 minutes")
        XCTAssertEqual(page.playlistId, "OLAK5uy_mO6LoBQmkXq6ZPyLQ6snqEs_IBlmbZAao")
        XCTAssertNotNil(page.thumbnail)
        XCTAssertEqual(page.tracks.count, 10)
        let first = page.tracks[0]
        XCTAssertEqual(first.title, "Don't Panic")
        XCTAssertEqual(first.videoId, "yWeuUwpEQfs")
        XCTAssertEqual(first.duration, 137)
        XCTAssertEqual(first.artist, "Coldplay")
        XCTAssertEqual(first.artistId, "UCIaFw5VBEK8qaW6nRpx_qnw")
        XCTAssertEqual(first.album, "Parachutes")
        XCTAssertEqual(first.playlistId, page.playlistId)
        XCTAssertEqual(first.thumbnail, page.thumbnail)
        XCTAssertTrue(first.isTrack)
        XCTAssertFalse(page.more.contains { $0.items.contains { $0.videoId == "yWeuUwpEQfs" } }, "tracks are not repeated as a shelf")
    }

    func testPlaylistPageReadsUploaderAndLength() throws {
        let page = try XCTUnwrap(CatalogParser.collection(in: try fixture("playlist")))
        XCTAssertEqual(page.kind, .playlist)
        XCTAssertTrue(page.title.hasPrefix("Clean Office Music Playlist 2026"))
        XCTAssertEqual(page.playlistId, "PLV9Y77TQ4I9dbaEOCCt_pdPavAXOXMkkN")
        XCTAssertEqual(page.detail, "12M views • 50 tracks • 2 hours, 55 minutes")
        XCTAssertEqual(page.tracks.count, 50)
        XCTAssertEqual(page.tracks[0].videoId, "aU-qND5MqC8")
        XCTAssertEqual(page.tracks[0].artist, "Polar Records")
        XCTAssertEqual(page.tracks[0].duration, 211)
    }

    func testArtistPageHasMixShuffleTopSongsAndAlbums() throws {
        let page = try XCTUnwrap(CatalogParser.artist(in: try fixture("artist")))
        XCTAssertEqual(page.name, "Coldplay")
        XCTAssertNotNil(page.thumbnail)
        XCTAssertEqual(page.radio?.playlistId, "RDEMuf6htoZivPnz-ZIwGU0dDA")
        XCTAssertEqual(page.shuffle?.playlistId, "RDAOuf6htoZivPnz-ZIwGU0dDA")
        XCTAssertEqual(page.songsBrowseId, "VLOLAK5uy_liXcxQvpMB2kqa4Ub-tAmhjT3u-SSQxKA")
        XCTAssertEqual(page.about, "Placeholder line one\nPlaceholder line two\n\nPlaceholder line three", "the bio, line breaks kept")
        XCTAssertEqual(page.shelves.first?.title, "Top songs")
        XCTAssertEqual(page.shelves.first?.style, .rows)
        let top = try XCTUnwrap(page.shelves.first?.items.first)
        XCTAssertEqual(top.title, "The Scientist")
        XCTAssertEqual(top.artist, "Coldplay")
        XCTAssertEqual(top.album, "A Rush of Blood to the Head")
        let albums = try XCTUnwrap(page.shelves.first { $0.title == "Albums" })
        XCTAssertEqual(albums.items.first?.kind, .album)
        XCTAssertEqual(albums.items.first?.title, "Moon Music (Full Moon Edition)")
        XCTAssertEqual(albums.items.first?.artist, "Coldplay", "a year is not the artist")
        XCTAssertNotNil(albums.items.first?.browseId)
        let fans = try XCTUnwrap(page.shelves.first { $0.title == "Fans might also like" })
        XCTAssertEqual(fans.items.first?.kind, .artist)
        XCTAssertEqual(fans.items.first?.artistId, fans.items.first?.browseId)
    }

    func testLyricsTabAndText() throws {
        XCTAssertEqual(CatalogParser.lyricsBrowseId(in: try fixture("next-song")), "MPLYt_oBucXyijinj-5")
        let lyrics = try XCTUnwrap(CatalogParser.lyrics(in: try fixture("lyrics")))
        XCTAssertTrue(lyrics.text.hasPrefix("Placeholder line one\n"))
        XCTAssertEqual(lyrics.source, "Source: Musixmatch")
        XCTAssertNil(CatalogParser.lyrics(in: ["contents": [:]]))
    }

    func testSuggestionsHaveQueriesThenItems() throws {
        let suggestions = CatalogParser.suggestions(in: try fixture("suggestions"))
        XCTAssertEqual(suggestions.queries.count, 6)
        XCTAssertEqual(suggestions.queries.first, "coldplay")
        XCTAssertEqual(suggestions.items.count, 5)
        XCTAssertTrue(suggestions.items.allSatisfy { !$0.title.isEmpty })
    }

    func testQueueSongsLinkTheirArtist() throws {
        let queue = try XCTUnwrap(CatalogParser.queue(in: try fixture("next")))
        XCTAssertEqual(queue.current?.artistId, "UCwZEU0wAwIyZb4x5G_KJp2w")
    }

    func testOldLibraryFilesStillLoad() throws {
        let saved = #"{"kind":"song","title":"Old","subtitle":"","artist":"A","album":"","videoId":"x"}"#
        let item = try JSONDecoder().decode(MediaItem.self, from: Data(saved.utf8))
        XCTAssertNil(item.artistId)
        XCTAssertEqual(item.videoId, "x")
    }
}
