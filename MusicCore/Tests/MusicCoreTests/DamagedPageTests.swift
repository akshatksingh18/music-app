import Foundation
import XCTest
@testable import MusicCore

/// A page whose shelves or rows changed shape: what cannot be read or opened is skipped,
/// never the page.
final class DamagedPageTests: XCTestCase {
    private func song(_ title: String, videoId: Any?) -> [String: Any] {
        var watch: [String: Any] = [:]
        if let videoId { watch["videoId"] = videoId }
        return ["musicTwoRowItemRenderer": [
            "title": ["runs": [["text": title]]],
            "subtitle": ["runs": [["text": "Song • Amy"]]],
            "navigationEndpoint": ["watchEndpoint": watch],
        ]]
    }

    private func album(_ title: String, browseId: String?) -> [String: Any] {
        var browse: [String: Any] = ["browseEndpointContextSupportedConfigs": [
            "browseEndpointContextMusicConfig": ["pageType": "MUSIC_PAGE_TYPE_ALBUM"]]]
        if let browseId { browse["browseId"] = browseId }
        return ["musicTwoRowItemRenderer": [
            "title": ["runs": [["text": title]]],
            "subtitle": ["runs": [["text": "Album • Amy"]]],
            "navigationEndpoint": ["browseEndpoint": browse],
        ]]
    }

    private func shelf(_ title: String, _ contents: [Any]) -> [String: Any] {
        ["musicCarouselShelfRenderer": [
            "header": ["musicCarouselShelfBasicHeaderRenderer": ["title": ["runs": [["text": title]]]]],
            "contents": contents,
        ]]
    }

    func testUnreadableShelvesAndRowsAreSkipped() {
        let page: [String: Any] = ["contents": ["sectionListRenderer": ["contents": [
            shelf("Good", [song("One", videoId: "v1"), album("Frank", browseId: "MPREb_1")]),
            shelf("Junk", ["text", 42, NSNull(), ["musicFancyNewRenderer": ["title": "?"]]]),
            shelf("Mixed", [song("No video", videoId: nil), song("Bad video", videoId: 7),
                            album("No page", browseId: nil), song("Two", videoId: "v2")]),
            ["musicCarouselShelfRenderer": "not a shelf"],
        ]]]]
        let shelves = CatalogParser.shelves(in: page)
        XCTAssertEqual(shelves.map(\.title), ["Good", "Mixed"])
        XCTAssertEqual(shelves.last?.items.map(\.title), ["Two"])
        XCTAssertEqual(CatalogParser.items(in: page).map(\.title), ["One", "Frank", "Two"])
    }

    func testATrackThatLostItsVideoDropsAlone() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "album", withExtension: "json", subdirectory: "Fixtures"))
        let text = try String(contentsOf: url, encoding: .utf8)
        let damaged = text.replacingOccurrences(
            of: #""videoId"\s*:\s*"yWeuUwpEQfs""#, with: #""videoId": null"#, options: .regularExpression)
        XCTAssertNotEqual(text, damaged)
        let page = try XCTUnwrap(CatalogParser.collection(in: CatalogParser.object(from: Data(damaged.utf8))))
        XCTAssertEqual(page.tracks.count, 9)
        XCTAssertFalse(page.tracks.contains { $0.title == "Don't Panic" })
        XCTAssertEqual(page.title, "Parachutes")
    }
}
