import Foundation
import XCTest
@testable import MusicCore

/// Smart shuffle mixes suggestions into a phone list.
final class SmartShuffleTests: XCTestCase {
    private func songs(_ prefix: String, _ count: Int) -> [MediaItem] {
        (1...count).map { MediaItem(kind: .song, title: "\(prefix)\($0)", artist: prefix, videoId: "\(prefix)\($0)") }
    }

    func testOneSuggestionAfterEveryThreeSongsNeverLast() {
        let list = songs("l", 7)
        let result = SmartShuffle.interleave(list, suggestions: songs("s", 5))
        XCTAssertEqual(result.mixed.compactMap(\.videoId), ["l1", "l2", "l3", "s1", "l4", "l5", "l6", "s2", "l7"])
        XCTAssertEqual(result.added.compactMap(\.videoId), ["s1", "s2"])
        XCTAssertEqual(SmartShuffle.interleave(songs("l", 3), suggestions: songs("s", 2)).added, [], "a list's last song stays last")
    }

    func testSuggestionsAlreadyInTheListOrTwiceAreSkippedAndTheLimitHolds() {
        let list = songs("l", 9)
        let suggestions = [list[0], songs("s", 1)[0], songs("s", 1)[0], MediaItem(kind: .album, title: "No ID")] + songs("t", 1)
        let result = SmartShuffle.interleave(list, suggestions: suggestions)
        XCTAssertEqual(result.added.compactMap(\.videoId), ["s1", "t1"])
        XCTAssertEqual(SmartShuffle.interleave(songs("l", 30), suggestions: songs("s", 20), limit: 4).added.count, 4)
        XCTAssertEqual(SmartShuffle.interleave(list, suggestions: []).mixed, list)
    }

    func testUpNextMarksSuggestionsAndRepeatAllLeavesThemOut() {
        var upNext = UpNext()
        XCTAssertEqual(upNext.mixIn(songs("s", 3)), 0, "only into a phone list")
        let list = songs("l", 6)
        upNext.startContext(Array(list.dropFirst()), name: "Runs", first: list[0])
        XCTAssertEqual(upNext.mixIn(songs("s", 3)), 1)
        XCTAssertEqual(upNext.context.count, 6)
        let suggestion = upNext.context[3]
        XCTAssertTrue(upNext.isSuggested(suggestion))
        XCTAssertFalse(upNext.isSuggested(list[1]))
        XCTAssertEqual(upNext.fullContext, list, "Repeat all plays the list as it was")
        upNext.keepSuggestion(suggestion)
        XCTAssertFalse(upNext.isSuggested(suggestion))

        let saved = try? JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(upNext))
        XCTAssertEqual(saved, upNext)
        upNext.startContext(list, name: "Again")
        XCTAssertNil(upNext.suggestedIds)
    }
}
