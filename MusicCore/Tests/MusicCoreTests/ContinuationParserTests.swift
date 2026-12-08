import Foundation
import XCTest
@testable import MusicCore

/// Long playlists: the continuation token after a page's tracks and both answer shapes, built
/// around one track entry of the anonymous playlist fixture.
final class ContinuationParserTests: XCTestCase {
    private func trackEntry() throws -> Any {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "playlist", withExtension: "json", subdirectory: "Fixtures"))
        let root = try CatalogParser.object(from: Data(contentsOf: url))
        let shelf = try XCTUnwrap(CatalogParser.first("musicPlaylistShelfRenderer", in: root))
        return try XCTUnwrap((shelf["contents"] as? [Any])?.first)
    }

    private func more(_ token: String) -> Any {
        ["continuationItemRenderer": ["continuationEndpoint": ["continuationCommand": ["token": token]]]]
    }

    func testFixturePageIsWholeAndAShelfWithMoreHasAToken() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "playlist", withExtension: "json", subdirectory: "Fixtures"))
        let page = try XCTUnwrap(CatalogParser.collection(in: try CatalogParser.object(from: Data(contentsOf: url))))
        XCTAssertNil(page.continuation, "the sections' own continuation is not the tracks'")
        let shelf: [String: Any] = ["contents": [try trackEntry(), more("T1")]]
        XCTAssertEqual(CatalogParser.trackContinuation(shelf: shelf), "T1")
        let older: [String: Any] = ["contents": [try trackEntry()], "continuations": [["nextContinuationData": ["continuation": "T0"]]]]
        XCTAssertEqual(CatalogParser.trackContinuation(shelf: older), "T0")
    }

    func testAppendedTracksAndTheNextToken() throws {
        let answer: [String: Any] = ["onResponseReceivedActions": [
            ["appendContinuationItemsAction": ["continuationItems": [try trackEntry(), try trackEntry(), more("T2")]]],
        ]]
        let (tracks, next) = CatalogParser.moreTracks(in: answer)
        XCTAssertEqual(tracks.count, 2)
        XCTAssertNotNil(tracks.first?.videoId)
        XCTAssertEqual(next, "T2")
    }

    func testOlderShelfContinuationAndTheLastPage() throws {
        let answer: [String: Any] = ["continuationContents": ["musicPlaylistShelfContinuation": [
            "contents": [try trackEntry()],
            "continuations": [["nextContinuationData": ["continuation": "T3"]]],
        ]]]
        let (tracks, next) = CatalogParser.moreTracks(in: answer)
        XCTAssertEqual(tracks.count, 1)
        XCTAssertEqual(next, "T3")
        let last: [String: Any] = ["onResponseReceivedActions": [
            ["appendContinuationItemsAction": ["continuationItems": [try trackEntry()]]],
        ]]
        XCTAssertNil(CatalogParser.moreTracks(in: last).continuation)
        XCTAssertTrue(CatalogParser.moreTracks(in: ["other": 1]).tracks.isEmpty)
    }
}
