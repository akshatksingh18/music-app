import Foundation
import XCTest
@testable import MusicCore

/// SponsorBlock's answer read into the parts of one video to skip.
final class SponsorBlockTests: XCTestCase {
    func testTheRequestCarriesOnlyTheHashPrefixAndTheCategory() throws {
        let url = try XCTUnwrap(SponsorBlock.url(hashPrefix: "AB12cdef"))
        XCTAssertEqual(url.host, "sponsor.ajay.app")
        XCTAssertEqual(url.path, "/api/skipSegments/ab12")
        let query = try XCTUnwrap(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(query.first { $0.name == "categories" }?.value, "[\"music_offtopic\"]")
        XCTAssertFalse(url.absoluteString.contains("synthetic"))
    }

    func testOnlyThisVideosSkipPartsAreKeptJoinedAndInOrder() {
        let data = Data("""
        [
          {"videoID": "other00001", "segments": [{"category": "music_offtopic", "actionType": "skip", "segment": [0, 30]}]},
          {"videoID": "synthetic1", "segments": [
            {"category": "music_offtopic", "actionType": "skip", "segment": [200.5, 240], "videoDuration": 240},
            {"category": "music_offtopic", "actionType": "skip", "segment": [0, 12.25], "videoDuration": 240},
            {"category": "music_offtopic", "actionType": "skip", "segment": [12.5, 20], "videoDuration": 240},
            {"category": "music_offtopic", "actionType": "mute", "segment": [100, 110]},
            {"category": "sponsor", "actionType": "skip", "segment": [120, 130]},
            {"category": "music_offtopic", "actionType": "skip", "segment": [150, 150.4]}
          ]}
        ]
        """.utf8)
        XCTAssertEqual(SponsorBlock.segments(in: data, videoId: "synthetic1"), [
            SkipSegment(start: 0, end: 20),
            SkipSegment(start: 200.5, end: 240),
        ])
        XCTAssertEqual(SponsorBlock.segments(in: data, videoId: "missing001"), [])
        XCTAssertEqual(SponsorBlock.segments(in: Data("Not Found".utf8), videoId: "synthetic1"), [])
    }

    func testAPartCoveringNearlyTheWholeVideoIsIgnored() {
        let data = Data("""
        [{"videoID": "synthetic1", "segments": [
          {"category": "music_offtopic", "actionType": "skip", "segment": [2, 290], "videoDuration": 300}
        ]}]
        """.utf8)
        XCTAssertEqual(SponsorBlock.segments(in: data, videoId: "synthetic1"), [])
    }
}
