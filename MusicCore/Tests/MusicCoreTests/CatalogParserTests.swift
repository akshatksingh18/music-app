import Foundation
import XCTest
@testable import MusicCore

final class CatalogParserTests: XCTestCase {
    private func fixture(_ name: String) throws -> Any {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try CatalogParser.object(from: Data(contentsOf: url))
    }

    func testHomeShelvesKeepPageOrderAndPlayableLists() throws {
        let shelves = CatalogParser.shelves(in: try fixture("home"))
        XCTAssertEqual(shelves.map(\.title), ["Today's biggest hits", "Trending community playlists"])
        XCTAssertEqual(shelves[0].items.count, 10)
        XCTAssertEqual(shelves[0].style, .cards)
        let first = shelves[0].items[0]
        XCTAssertEqual(first.kind, .playlist)
        XCTAssertEqual(first.title, "I Don't Usually Like Country, But...")
        XCTAssertEqual(first.playlistId, "RDCLAK5uy_lh9j06SFv0SNONsFwBtUqWDyqFZLIfMAE")
        XCTAssertNotNil(first.thumbnail)
        XCTAssertEqual(shelves[1].items[0].artist, "SHUBH9899", "the view count is not a name")
    }

    func testAShelfKeepsTheLineAndPictureOverItsTitle() {
        let shelf: [String: Any] = ["header": ["musicCarouselShelfBasicHeaderRenderer": [
            "strapline": ["runs": [["text": "More like"]]],
            "thumbnail": ["musicThumbnailRenderer": ["thumbnail": ["thumbnails": [["url": "https://example.com/a.jpg", "width": 60, "height": 60]]]]],
        ]]]
        let about = CatalogParser.shelfAbout(shelf)
        XCTAssertEqual(about.line, "More like")
        XCTAssertNotNil(about.picture)
        let plain = CatalogParser.shelfAbout(["header": ["musicCarouselShelfBasicHeaderRenderer": [String: Any]()]])
        XCTAssertNil(plain.line)
        XCTAssertNil(plain.picture)
    }

    func testExplicitSongsAndAlbumsAreMarked() throws {
        let songs = CatalogParser.shelves(in: try fixture("search-songs"))[0].items
        XCTAssertEqual(songs.filter { $0.isExplicit == true }.count, 5)
        XCTAssertEqual(songs.filter { $0.isExplicit == nil }.count, 15, "the others carry no mark")
        let albums = try XCTUnwrap(CatalogParser.artist(in: try fixture("artist"))).shelves.flatMap(\.items)
        XCTAssertTrue(albums.contains { $0.kind == .album && $0.isExplicit == true }, "a card's badge is under its title")
        let old = try JSONDecoder().decode(MediaItem.self, from: Data(#"{"kind":"song","title":"A","subtitle":"","artist":"","album":""}"#.utf8))
        XCTAssertNil(old.isExplicit, "a library saved before still reads")
    }

    func testSongShelfIsRowsWithArtistAlbumAndDuration() throws {
        let shelves = CatalogParser.shelves(in: try fixture("search-songs"))
        XCTAssertEqual(shelves.count, 1)
        XCTAssertEqual(shelves[0].style, .rows)
        XCTAssertEqual(shelves[0].items.count, 20)
        let song = shelves[0].items[0]
        XCTAssertEqual(song.kind, .song)
        XCTAssertEqual(song.title, "Night Drive")
        XCTAssertEqual(song.artist, "24herbs")
        XCTAssertEqual(song.album, "Night Drive")
        XCTAssertEqual(song.duration, 234)
        XCTAssertEqual(song.videoId, "j8Xniwz3pmY")
        XCTAssertEqual(song.radioPlaylistId, "RDAMVMj8Xniwz3pmY")
    }

    func testSearchGroupsResultsUnderATopResult() throws {
        let results = CatalogParser.searchResults(in: try fixture("search"))
        let top = try XCTUnwrap(results.top)
        XCTAssertEqual(top.kind, .song)
        XCTAssertEqual(top.videoId, "4elrJ_jp0AI")
        XCTAssertFalse(results.songs.contains { $0.id == top.id }, "the top result is not repeated")
        XCTAssertGreaterThanOrEqual(results.songs.count, 3)
        XCTAssertFalse(results.albums.isEmpty)
        XCTAssertFalse(results.playlists.isEmpty)
        XCTAssertFalse(results.artists.isEmpty)
        XCTAssertFalse(results.videos.isEmpty)
        let album = try XCTUnwrap(results.albums.first)
        XCTAssertNotNil(album.playlistId, "albums play from their own list")
        XCTAssertTrue(album.browseId?.hasPrefix("MPRE") ?? false)
        let artist = try XCTUnwrap(results.artists.first)
        XCTAssertEqual(artist.artist, artist.title)
    }

    func testQueueMarksTheCurrentSongAndListsTheRest() throws {
        let queue = try XCTUnwrap(CatalogParser.queue(in: try fixture("next")))
        XCTAssertEqual(queue.playlistId, "RDAMVMdQw4w9WgXcQ")
        XCTAssertEqual(queue.entries.count, 10)
        XCTAssertTrue(queue.entries[0].isCurrent)
        XCTAssertEqual(queue.entries[0].item.title, "Never Gonna Give You Up")
        XCTAssertEqual(queue.entries[0].item.artist, "Rick Astley")
        XCTAssertEqual(queue.entries[0].item.duration, 214)
        XCTAssertEqual(queue.upcoming.count, 9)
        XCTAssertTrue(queue.upcoming.allSatisfy { $0.item.videoId != nil })
    }

    func testARadioQueueHasItsTunings() throws {
        let tunings = try XCTUnwrap(CatalogParser.queue(in: try fixture("next"))).tunings
        XCTAssertEqual(Array(tunings.prefix(4).map(\.title)), ["All", "Popular", "Discover", "Deep cuts"])
        XCTAssertEqual(tunings.filter(\.isSelected).map(\.title), ["All"])
        XCTAssertEqual(tunings[0].playlistId, "RDAMVMdQw4w9WgXcQ")
        XCTAssertEqual(tunings[3].playlistId, "RDATpXvdQw4w9WgXcQ")
        XCTAssertEqual(tunings[3].params?.hasPrefix("ggU0"), true)
        XCTAssertTrue(tunings.contains { $0.title == "Rock" })
        XCTAssertEqual(Set(tunings.map(\.title)).count, tunings.count)
        let header: [String: Any] = ["chipCloudChipRenderer": [
            "text": ["runs": [["text": "Sign in"]]], "navigationEndpoint": ["signInEndpoint": [:]]]]
        XCTAssertTrue(CatalogParser.radioTunings(in: ["chips": [header]]).isEmpty)
    }

    func testHomeHasItsMoodChipsBesideItsShelves() throws {
        let feed = CatalogParser.homeFeed(in: try fixture("home"))
        XCTAssertEqual(feed.shelves.map(\.title), CatalogParser.shelves(in: try fixture("home")).map(\.title))
        XCTAssertEqual(Array(feed.chips.prefix(3).map(\.title)), ["Podcasts", "Relax", "Sleep"])
        XCTAssertEqual(feed.chips.count, 11)
        XCTAssertTrue(feed.chips.allSatisfy { $0.params.hasPrefix("ggNC") })
        let other: [String: Any] = ["chipCloudChipRenderer": [
            "text": ["runs": [["text": "Charts"]]], "navigationEndpoint": ["browseEndpoint": ["browseId": "FEmusic_charts"]]]]
        let bare: [String: Any] = ["chipCloudChipRenderer": [
            "text": ["runs": [["text": "All"]]], "navigationEndpoint": ["browseEndpoint": ["browseId": "FEmusic_home"]]]]
        XCTAssertTrue(CatalogParser.homeChips(in: ["chips": [other, bare]]).isEmpty, "other pages and Home unfiltered are no moods")
    }

    func testHomeGoesOnAfterItsFirstShelves() throws {
        let first = CatalogParser.homeFeed(in: try fixture("home"))
        XCTAssertEqual(first.continuation?.isEmpty, false, "Home's first answer names the next one")
        func shelf(_ title: String, _ id: String) -> [String: Any] {
            ["musicCarouselShelfRenderer": [
                "header": ["musicCarouselShelfBasicHeaderRenderer": ["title": ["runs": [["text": title]]]]],
                "contents": [["musicTwoRowItemRenderer": [
                    "title": ["runs": [["text": "List \(id)"]]],
                    "navigationEndpoint": ["browseEndpoint": [
                        "browseId": "VLPL\(id)",
                        "browseEndpointContextSupportedConfigs": ["browseEndpointContextMusicConfig": [
                            "pageType": "MUSIC_PAGE_TYPE_PLAYLIST"]]]]]]]]]
        }
        let next: [String: Any] = ["continuationContents": ["sectionListContinuation": [
            "contents": [shelf("Mixed for you", "one")],
            "continuations": [["nextContinuationData": ["continuation": "part-3"]]]]]]
        let more = CatalogParser.homeFeed(in: next)
        XCTAssertEqual(more.shelves.map(\.title), ["Mixed for you"])
        XCTAssertEqual(more.continuation, "part-3")

        let newer: [String: Any] = ["onResponseReceivedActions": [["appendContinuationItemsAction": [
            "continuationItems": [shelf("Long listens", "two"), ["continuationItemRenderer": [
                "continuationEndpoint": ["continuationCommand": ["token": "part-4"]]]]]]]]]
        XCTAssertEqual(CatalogParser.homeFeed(in: newer).shelves.map(\.title), ["Long listens"])
        XCTAssertEqual(CatalogParser.homeFeed(in: newer).continuation, "part-4")

        let last: [String: Any] = ["continuationContents": ["sectionListContinuation": ["contents": [shelf("Last", "three")]]]]
        XCTAssertNil(CatalogParser.homeFeed(in: last).continuation)
        XCTAssertEqual(HomeFeed.joined(more.shelves, more.shelves + CatalogParser.shelves(in: last)).map(\.title),
                       ["Mixed for you", "Last"], "a shelf already there is not repeated")
    }

    func testMoodsComeInTwoGroupsWithPagesAndColours() throws {
        let groups = CatalogParser.moodGroups(in: try fixture("moods"))
        XCTAssertEqual(groups.map(\.title), ["Moods & moments", "Genres"])
        let chill = try XCTUnwrap(groups[0].moods.first { $0.title == "Chill" })
        XCTAssertEqual(chill.browseId, "FEmusic_moods_and_genres_category")
        XCTAssertEqual(chill.params, "ggMPOg1uX1JOQWZFeDByc2Jm")
        XCTAssertEqual(chill.color, 4_288_988_671)
    }

    func testMoodPageReadsLikeHome() throws {
        let shelves = CatalogParser.shelves(in: try fixture("mood-category"))
        XCTAssertEqual(shelves.map(\.title), ["Coffee shop blends", "Unwind + explore", "Mindfulness & meditation"])
        XCTAssertTrue(shelves.allSatisfy { $0.items.allSatisfy { $0.playlistId != nil } })
    }

    func testReadingHelpers() {
        XCTAssertEqual(CatalogParser.seconds("3:54"), 234)
        XCTAssertEqual(CatalogParser.seconds("1:02:10"), 3730)
        XCTAssertNil(CatalogParser.seconds("2026"))
        XCTAssertNil(CatalogParser.seconds("3:5"))
        XCTAssertTrue(CatalogParser.isCount("1.4M views"))
        XCTAssertFalse(CatalogParser.isCount("Mira Vale"))
        let item = MediaItem(kind: .song, title: "T", thumbnail: URL(string: "https://lh3.googleusercontent.com/abc=w120-h120-l90-rj"))
        XCTAssertEqual(item.artwork(size: 544)?.absoluteString, "https://lh3.googleusercontent.com/abc=w544-h544-l90-rj")
    }

    func testNextResponseGivesTheLyricsAndRelatedTabs() {
        func tab(_ id: String) -> [String: Any] {
            ["tabRenderer": ["endpoint": ["browseEndpoint": ["browseId": id]]]]
        }
        let root: [String: Any] = [
            "contents": ["tabs": [tab("MPLYt_lyrics1"), tab("MPTRt_related1")]],
            "playlistPanelRenderer": ["playlistId": "RDAMVMx", "contents": []],
        ]
        XCTAssertEqual(CatalogParser.lyricsBrowseId(in: root), "MPLYt_lyrics1")
        XCTAssertEqual(CatalogParser.relatedBrowseId(in: root), "MPTRt_related1")
        XCTAssertEqual(CatalogParser.queue(in: root)?.relatedBrowseId, "MPTRt_related1")
        XCTAssertNil(CatalogParser.relatedBrowseId(in: ["contents": ["tabs": [tab("MPLYt_only")]]]))
    }
}

