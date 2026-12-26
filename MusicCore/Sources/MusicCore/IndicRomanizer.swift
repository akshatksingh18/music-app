import Foundation

/// Hindi (Devanagari), Punjabi (Gurmukhi), Gujarati, Telugu and Kannada lyrics in the everyday Latin spelling people type
/// ("pyaar", "zindagi", "aankhein"), for the lyrics' Pronunciation lines. Works on Unicode scalars
/// (a letter and its vowel sign are one Swift Character). The silent "a" is dropped at the end of
/// a word and between two sounded syllables (kar-na, not ka-ra-na), as Hindi speakers say it;
/// long vowels are doubled inside a word and single at its end (teri, jeena). Telugu and Kannada
/// say every "a" (prema), so theirs all stay.
public enum IndicRomanizer {
    /// Whether text has letters of these scripts.
    public static func applies(to text: String) -> Bool {
        text.unicodeScalars.contains { isIndic($0.value) }
    }

    /// The text with every word of these scripts spelled in Latin letters; the rest kept.
    public static func romanize(_ text: String) -> String {
        var output = ""
        var word: [UInt32] = []
        var southern = false
        func render(_ word: [UInt32]) -> String { spell(word, southern: southern) }
        for scalar in text.unicodeScalars {
            let value = shared(scalar.value)
            southern = value == scalar.value ? southern && !word.isEmpty : scalar.value >= 0x0C00
            if let digit = digit(value) {
                output += render(word) + digit
                word = []
            } else if isIndic(value), !dropped.contains(value) {
                word.append(value)
            } else {
                output += render(word)
                word = []
                if !dropped.contains(value) { output.unicodeScalars.append(scalar) }
            }
        }
        return output + render(word)
    }

    // MARK: Spelling one word

    private struct Syllable {
        var consonant: String
        /// nil after a virama (the consonant joins the next one); "a" is the inherent vowel.
        var vowel: String?
        var nasal = false
        var visarga = false
        var doubled = false
        var silent = false
        var sounded: Bool { vowel != nil && !silent }
    }

    private static func spell(_ word: [UInt32], southern: Bool) -> String {
        guard !word.isEmpty else { return "" }
        var syllables = parse(word)
        if !southern { dropSilentA(&syllables) }
        var text = ""
        for index in syllables.indices {
            let syllable = syllables[index]
            let next = index + 1 < syllables.count ? syllables[index + 1] : nil
            let previous = index > 0 ? syllables[index - 1] : nil
            var consonant = syllable.consonant
            if let previous, previous.vowel == nil, !southern {
                if consonant == "v" { consonant = "w" }  // khwaab, swar
                if consonant == "n", previous.consonant == "j" {  // gyaan
                    text.removeLast()
                    text += "g"
                    consonant = "y"
                }
            }
            if syllable.doubled, let first = consonant.first { text.append(first) }
            text += consonant
            if syllable.sounded, let vowel = syllable.vowel {
                let inside = syllable.nasal || next != nil
                switch vowel {
                case "aa": text += inside ? "aa" : "a"
                case "ii": text += inside ? "ee" : "i"
                case "uu": text += inside ? "oo" : "u"
                case "e" where syllable.nasal && !southern: text += "ei"
                default: text += vowel
                }
            }
            if syllable.nasal {
                let following = next?.consonant.first
                let closes = next == nil && southern  // dhyaanam
                text += closes || following == "p" || following == "b" || following == "m" ? "m" : "n"
            }
            if syllable.visarga { text += "h" }
        }
        return text
    }

    private static func parse(_ word: [UInt32]) -> [Syllable] {
        var syllables: [Syllable] = []
        var doubleNext = false
        var index = 0
        while index < word.count {
            let value = word[index]
            if var consonant = consonants[value] {
                if index + 1 < word.count, nukta.contains(word[index + 1]) {
                    consonant = withNukta[value] ?? consonant
                    index += 1
                }
                syllables.append(Syllable(consonant: consonant, vowel: "a", doubled: doubleNext))
                doubleNext = false
            } else if let vowel = vowels[value] {
                syllables.append(Syllable(consonant: "", vowel: vowel))
            } else if let sign = signs[value], !syllables.isEmpty {
                syllables[syllables.count - 1].vowel = sign
            } else if virama.contains(value), !syllables.isEmpty {
                syllables[syllables.count - 1].vowel = nil
            } else if nasals.contains(value), !syllables.isEmpty {
                syllables[syllables.count - 1].nasal = true
            } else if value == 0x0903, !syllables.isEmpty {
                syllables[syllables.count - 1].visarga = true
            } else if value == 0x0A71 {
                doubleNext = true
            }
            index += 1
        }
        return syllables
    }

    /// The silent inherent "a": at the end of a word (unless a cluster comes before: mitra), and
    /// in the middle between a sounded syllable and one with a vowel, from the end backwards.
    private static func dropSilentA(_ syllables: inout [Syllable]) {
        let count = syllables.count
        guard count > 1 else { return }
        let last = syllables[count - 1]
        if last.vowel == "a", !last.consonant.isEmpty, !last.nasal, !last.visarga, syllables[count - 2].vowel != nil {
            syllables[count - 1].silent = true
        }
        guard count > 2 else { return }
        for index in stride(from: count - 2, through: 1, by: -1) {
            let syllable = syllables[index]
            guard syllable.vowel == "a", !syllable.consonant.isEmpty, !syllable.nasal, !syllable.silent else { continue }
            let previous = syllables[index - 1]
            guard previous.sounded, !previous.nasal, syllables[index + 1].sounded else { continue }
            // zin-da-gi: the syllable before must not start with a cluster's second consonant.
            if index >= 2, syllables[index - 2].vowel == nil, !previous.consonant.isEmpty { continue }
            syllables[index].silent = true
        }
    }

    // MARK: Letters

    private static func isIndic(_ value: UInt32) -> Bool {
        let value = shared(value)
        return (0x0900...0x097F).contains(value) || (0x0A00...0x0A7F).contains(value)
    }

    /// Unicode lays Gujarati, Telugu and Kannada out as Devanagari, so each letter has its twin there.
    private static func shared(_ value: UInt32) -> UInt32 {
        switch value {
        case 0x0A80...0x0AFF, 0x0C00...0x0CFF: 0x0900 + value & 0x7F
        default: value
        }
    }

    private static func digit(_ value: UInt32) -> String? {
        if (0x0966...0x096F).contains(value) { return String(value - 0x0966) }
        if (0x0A66...0x0A6F).contains(value) { return String(value - 0x0A66) }
        return nil
    }

    private static let virama: Set<UInt32> = [0x094D, 0x0A4D]
    private static let nasals: Set<UInt32> = [0x0901, 0x0902, 0x0A02, 0x0A70]
    private static let nukta: Set<UInt32> = [0x093C, 0x0A3C]
    /// Avagraha and the dandas: not spoken.
    private static let dropped: Set<UInt32> = [0x093D, 0x0964, 0x0965]

    private static let consonants: [UInt32: String] = [
        0x0915: "k",
        0x0916: "kh",
        0x0917: "g",
        0x0918: "gh",
        0x0919: "n",
        0x091A: "ch",
        0x091B: "chh",
        0x091C: "j",
        0x091D: "jh",
        0x091E: "n",
        0x091F: "t",
        0x0920: "th",
        0x0921: "d",
        0x0922: "dh",
        0x0923: "n",
        0x0924: "t",
        0x0925: "th",
        0x0926: "d",
        0x0927: "dh",
        0x0928: "n",
        0x092A: "p",
        0x092B: "ph",
        0x092C: "b",
        0x092D: "bh",
        0x092E: "m",
        0x092F: "y",
        0x0930: "r",
        0x0931: "r",
        0x0932: "l",
        0x0933: "l",
        0x0935: "v",
        0x0936: "sh",
        0x0937: "sh",
        0x0938: "s",
        0x0939: "h",
        0x0958: "q",
        0x0959: "kh",
        0x095A: "gh",
        0x095B: "z",
        0x095C: "d",
        0x095D: "dh",
        0x095E: "f",
        0x095F: "y",
        0x0A15: "k",
        0x0A16: "kh",
        0x0A17: "g",
        0x0A18: "gh",
        0x0A19: "n",
        0x0A1A: "ch",
        0x0A1B: "chh",
        0x0A1C: "j",
        0x0A1D: "jh",
        0x0A1E: "n",
        0x0A1F: "t",
        0x0A20: "th",
        0x0A21: "d",
        0x0A22: "dh",
        0x0A23: "n",
        0x0A24: "t",
        0x0A25: "th",
        0x0A26: "d",
        0x0A27: "dh",
        0x0A28: "n",
        0x0A2A: "p",
        0x0A2B: "ph",
        0x0A2C: "b",
        0x0A2D: "bh",
        0x0A2E: "m",
        0x0A2F: "y",
        0x0A30: "r",
        0x0A32: "l",
        0x0A33: "l",
        0x0A35: "v",
        0x0A36: "sh",
        0x0A38: "s",
        0x0A39: "h",
        0x0A59: "kh",
        0x0A5A: "gh",
        0x0A5B: "z",
        0x0A5C: "d",
        0x0A5E: "f",
    ]
    private static let withNukta: [UInt32: String] = [
        0x0915: "q",
        0x0916: "kh",
        0x0917: "gh",
        0x091C: "z",
        0x0921: "d",
        0x0922: "dh",
        0x092B: "f",
        0x092F: "y",
        0x0A16: "kh",
        0x0A17: "gh",
        0x0A1C: "z",
        0x0A2B: "f",
        0x0A32: "l",
        0x0A38: "sh",
    ]
    private static let vowels: [UInt32: String] = [
        0x0905: "a",
        0x0906: "aa",
        0x0907: "i",
        0x0908: "ii",
        0x0909: "u",
        0x090A: "uu",
        0x090B: "ri",
        0x090D: "e",
        0x090E: "e",
        0x090F: "e",
        0x0910: "ai",
        0x0911: "o",
        0x0912: "o",
        0x0913: "o",
        0x0914: "au",
        0x0A05: "a",
        0x0A06: "aa",
        0x0A07: "i",
        0x0A08: "ii",
        0x0A09: "u",
        0x0A0A: "uu",
        0x0A0F: "e",
        0x0A10: "ai",
        0x0A13: "o",
        0x0A14: "au",
    ]
    private static let signs: [UInt32: String] = [
        0x093E: "aa",
        0x093F: "i",
        0x0940: "ii",
        0x0941: "u",
        0x0942: "uu",
        0x0943: "ri",
        0x0945: "e",
        0x0946: "e",
        0x0947: "e",
        0x0948: "ai",
        0x0949: "o",
        0x094A: "o",
        0x094B: "o",
        0x094C: "au",
        0x0A3E: "aa",
        0x0A3F: "i",
        0x0A40: "ii",
        0x0A41: "u",
        0x0A42: "uu",
        0x0A47: "e",
        0x0A48: "ai",
        0x0A4B: "o",
        0x0A4C: "au",
    ]
}
