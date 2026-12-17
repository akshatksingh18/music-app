import XCTest
@testable import MusicCore

/// Album, playlist and artist pages tinted after their artwork.
final class ArtworkTintTests: XCTestCase {
    private func luminance(_ c: (red: Double, green: Double, blue: Double)) -> Double {
        0.2126 * c.red + 0.7152 * c.green + 0.0722 * c.blue
    }

    func testTheTintIsADarkShadeOfTheArtwork() throws {
        let bright = try XCTUnwrap(ArtworkTint.pageColor(red: 1, green: 0.5, blue: 0.1))
        XCTAssertEqual(luminance(bright), 0.12, accuracy: 0.001)
        XCTAssertGreaterThan(bright.red, bright.green, "keeps the hue")
        XCTAssertGreaterThan(bright.green, bright.blue)
        let dim = try XCTUnwrap(ArtworkTint.pageColor(red: 0.1, green: 0.02, blue: 0.2))
        XCTAssertEqual(luminance(dim), 0.12, accuracy: 0.001, "dark artwork is lifted to the same shade")
    }

    func testGreyOrBlackArtworkLeavesThePagePlain() {
        XCTAssertNil(ArtworkTint.pageColor(red: 0.5, green: 0.5, blue: 0.52), "grey")
        XCTAssertNil(ArtworkTint.pageColor(red: 1, green: 1, blue: 1), "white")
        XCTAssertNil(ArtworkTint.pageColor(red: 0.01, green: 0, blue: 0.1), "near black")
        XCTAssertNotNil(ArtworkTint.pageColor(red: 2, green: -1, blue: 0), "out-of-range values are clamped")
    }

    func testACardIsABrighterShadeAndGreyArtworkGivesGrey() {
        let card = ArtworkTint.cardColor(red: 0.2, green: 0.4, blue: 0.9)
        XCTAssertEqual(luminance(card), 0.2, accuracy: 0.001, "brighter than a page's 0.12")
        XCTAssertGreaterThan(card.blue, card.green, "keeps the hue")
        let grey = ArtworkTint.cardColor(red: 0.5, green: 0.5, blue: 0.5)
        XCTAssertEqual(grey.red, ArtworkTint.cardGrey.red)
        XCTAssertEqual(grey.blue, ArtworkTint.cardGrey.blue)
    }
}
