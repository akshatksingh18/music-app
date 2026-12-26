import Foundation
import XCTest
@testable import MusicCore

/// Lyrics pronunciation for Hindi and Punjabi: the everyday Latin spelling.
final class IndicRomanizerTests: XCTestCase {
    func testCommonLyricWordsAreSpelledTheWayPeopleTypeThem() {
        let words: [String: String] = [
            "मुझे": "mujhe",
            "प्यार": "pyaar",
            "दिल": "dil",
            "है": "hai",
            "मैं": "main",
            "हूँ": "hoon",
            "क्या": "kya",
            "और": "aur",
            "ज़िंदगी": "zindagi",
            "समझना": "samajhna",
            "करना": "karna",
            "आँखें": "aankhein",
            "तेरी": "teri",
            "ख़्वाब": "khwaab",
            "ज्ञान": "gyaan",
            "में": "mein",
            "रात": "raat",
            "हमारा": "hamaara",
            "अपना": "apna",
            "दिलबर": "dilbar",
            "न": "na",
            "तू": "tu",
            "मित्र": "mitra",
            "अंबर": "ambar",
            "हैं": "hain",
            "तुम्हें": "tumhein",
            "दुनिया": "duniya",
            "सपने": "sapne",
            "बारिश": "baarish",
            "ਦਿਲ": "dil",
            "ਸੋਹਣਾ": "sohna",
            "ਮੈਂ": "main",
            "ਤੇਰੇ": "tere",
            "ਪੱਕਾ": "pakka",
            "ਅੱਖ": "akkh",
            "तुम ही हो": "tum hi ho",
            "Hello दिल!": "Hello dil!",
            "२०२६": "2026",
            "कभी कभी": "kabhi kabhi",
            "चलते चलते": "chalte chalte",
            "मोहब्बत": "mohabbat",
            "धड़कन": "dhadkan",
            "नज़र": "nazar",
            "सनम": "sanam",
            "जानेमन": "jaaneman",
            "कहाँ": "kahaan",
            "लड़की": "ladki",
            "पढ़ना": "padhna",
            "जीना": "jeena",
            "फूल": "phool",
            "ਕੁੜੀ": "kudi",
        ]
        for (word, spelling) in words {
            XCTAssertEqual(IndicRomanizer.romanize(word), spelling, word)
        }
    }

    func testPrecomposedNuktaLettersMatchTheTwoPartOnes() {
        XCTAssertEqual(IndicRomanizer.romanize("\u{095B}\u{093F}\u{0902}\u{0926}\u{0917}\u{0940}"), "zindagi")
        XCTAssertEqual(IndicRomanizer.romanize("\u{0928}\u{095B}\u{0930}"), "nazar")
    }

    func testGujaratiTeluguAndKannada() {
        let words = [
            "પ્રેમ": "prem",
            "હું": "hun",
            "ప్రేమ": "prema",
            "నువ్వు": "nuvvu",
            "ధ్యానం": "dhyaanam",
            "ನನ್ನ": "nanna",
            "ಪ್ರೀತಿ": "preeti",
            "ప్రేమ दिल": "prema dil",
        ]
        for (word, spelling) in words {
            XCTAssertEqual(IndicRomanizer.romanize(word), spelling, word)
        }
    }

    func testOnlyIndicTextIsTouched() {
        XCTAssertTrue(IndicRomanizer.applies(to: "Hello दिल"))
        XCTAssertTrue(IndicRomanizer.applies(to: "ਦਿਲ"))
        XCTAssertFalse(IndicRomanizer.applies(to: "Hello, world"))
        XCTAssertFalse(IndicRomanizer.applies(to: "Привет"))
        XCTAssertEqual(IndicRomanizer.romanize("Привет, world"), "Привет, world")
        XCTAssertEqual(IndicRomanizer.romanize("दिल। दिल॥"), "dil dil")
        XCTAssertEqual(IndicRomanizer.romanize(""), "")
    }
}
