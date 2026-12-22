import XCTest
@testable import MusicCore

/// The vivid colours of tiles, posters, cards and page tops.
final class TileColorTests: XCTestCase {
    private func image(_ parts: [(count: Int, red: UInt8, green: UInt8, blue: UInt8)]) -> [UInt8] {
        parts.flatMap { part in (0..<part.count).flatMap { _ in [part.red, part.green, part.blue, 255] } }
    }

    func testTheColourCoveringMostOfTheCoverWins() throws {
        let blue = try XCTUnwrap(TileColor.hue(rgba: image([(60, 20, 40, 220), (40, 220, 30, 30)])))
        XCTAssertEqual(blue, 234, accuracy: 2, "blue, not the purple between the two")
        let onBlack = try XCTUnwrap(TileColor.hue(rgba: image([(85, 5, 5, 5), (15, 20, 200, 60)])))
        XCTAssertEqual(onBlack, 133, accuracy: 2, "a green subject on black")
    }

    func testRedsOnBothSidesOfZeroCountTogether() throws {
        let red = try XCTUnwrap(TileColor.hue(rgba: image([(50, 220, 20, 40), (50, 220, 40, 20)])))
        XCTAssertLessThan(min(red, 360 - red), 3)
    }

    func testGreyCoversHaveNoHueAndTakeOneFromTheirName() {
        XCTAssertNil(TileColor.hue(rgba: image([(50, 0, 0, 0), (50, 200, 200, 202)])))
        XCTAssertNil(TileColor.hue(rgba: []))
        XCTAssertEqual(TileColor.hue(for: "Night drive"), TileColor.hue(for: "Night drive"))
        XCTAssertTrue(TileColor.hues.contains(TileColor.hue(for: "Night drive")))
    }

    func testAMoodsStripeColourGivesItsHue() throws {
        XCTAssertEqual(try XCTUnwrap(TileColor.hue(argb: 0xFF00_80FF)), 210, accuracy: 1)
        XCTAssertNil(TileColor.hue(argb: 0xFF80_8080))
    }

    func testWhiteTextReadsOnEveryHue() {
        for hue in stride(from: -30.0, through: 390, by: 5) {
            for darker in [0, 0.05, 0.07] {
                let color = TileColor.paint(hue, darker: darker)
                XCTAssertGreaterThanOrEqual(1.05 / (TileColor.luminance(color) + 0.05), 4.5, "hue \(hue)")
                XCTAssertGreaterThan(max(color.red, color.green, color.blue), 0.35, "still a colour, hue \(hue)")
            }
        }
    }

    func testPaintKeepsTheHue() {
        let red = TileColor.paint(0)
        XCTAssertEqual(red.red, 0.6336, accuracy: 0.001)
        XCTAssertEqual(red.green, 0.0864, accuracy: 0.001)
        XCTAssertEqual(red.blue, red.green, accuracy: 0.001)
        let blue = TileColor.paint(-120)
        XCTAssertEqual(blue.blue, 0.6336, accuracy: 0.001, "wraps round")
    }
}
