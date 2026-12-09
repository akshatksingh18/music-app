import Foundation
import XCTest
@testable import MusicCore

/// Picking lyric lines for a share card, and the card's colour (synthetic lyrics).
final class LyricsShareTests: XCTestCase {
    private let synced = SyncedLyrics(lines: [
        LyricLine(time: 0, text: "First", index: 0, words: []),
        LyricLine(time: 5, text: " ", index: 1, words: []),
        LyricLine(time: 10, text: "Second", index: 2, words: []),
        LyricLine(time: 15, text: "Third", index: 3, words: []),
    ])

    func testLinesSkipBlanksAndFallBackToPlainText() {
        XCTAssertEqual(LyricsShare.lines(synced: synced, plain: "ignored"), ["First", "Second", "Third"])
        XCTAssertEqual(LyricsShare.lines(synced: nil, plain: "One\n\n  Two  \r\nThree"), ["One", "Two", "Three"])
        XCTAssertEqual(LyricsShare.lines(synced: nil, plain: nil), [])
    }

    func testTheLineBeingSungIsPickedFirst() {
        XCTAssertEqual(LyricsShare.initialSelection(synced: synced, position: 11, count: 3), 1...1, "Second, after a blank")
        XCTAssertEqual(LyricsShare.initialSelection(synced: synced, position: 99, count: 3), 2...2)
        XCTAssertEqual(LyricsShare.initialSelection(synced: nil, position: 11, count: 3), 0...0)
        XCTAssertNil(LyricsShare.initialSelection(synced: synced, position: 11, count: 0))
    }

    func testTappingGrowsShrinksAndRestarts() {
        var selection: ClosedRange<Int>? = LyricsShare.toggle(3, in: nil)
        XCTAssertEqual(selection, 3...3)
        selection = LyricsShare.toggle(4, in: selection)
        selection = LyricsShare.toggle(2, in: selection)
        XCTAssertEqual(selection, 2...4)
        XCTAssertEqual(LyricsShare.toggle(2, in: selection), 3...4, "an end line leaves")
        XCTAssertEqual(LyricsShare.toggle(4, in: selection), 2...3)
        XCTAssertEqual(LyricsShare.toggle(3, in: selection), 3...3, "a middle line starts again")
        XCTAssertEqual(LyricsShare.toggle(9, in: selection), 9...9, "a line apart starts again")
        XCTAssertNil(LyricsShare.toggle(3, in: 3...3), "the only line leaves")
        XCTAssertEqual(LyricsShare.toggle(5, in: 0...4), 5...5, "five lines at most")
    }

    func testTheCardStaysDarkEnoughForWhiteText() {
        let bright = LyricsShare.cardColor(red: 1, green: 0.9, blue: 0.2)
        let luminance = 0.2126 * bright.red + 0.7152 * bright.green + 0.0722 * bright.blue
        XCTAssertEqual(luminance, 0.18, accuracy: 0.001)
        XCTAssertGreaterThan(bright.red, bright.blue, "keeps the hue")
        let dark = LyricsShare.cardColor(red: 0.3, green: 0.1, blue: 0.1)
        XCTAssertEqual(dark.red, 0.3, accuracy: 0.0001)
        let black = LyricsShare.cardColor(red: 0, green: 0, blue: 0)
        XCTAssertEqual(black.green, 0.16, accuracy: 0.0001)
    }
}
