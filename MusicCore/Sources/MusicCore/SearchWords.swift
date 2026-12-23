import Foundation

/// A search typed in the library: every word must appear in a song's fields, in any order,
/// ignoring case and accents. `close` also allows a slip of the finger in longer words.
public struct SearchWords: Sendable {
    /// Words this long may have one typing mistake, and from `twoMistakes` on two.
    static let oneMistake = 4, twoMistakes = 8

    let words: [String]

    public init(_ text: String) {
        words = LocalLibrary.normalized(text).split(whereSeparator: \.isWhitespace).map(String.init)
    }

    public var isEmpty: Bool { words.isEmpty }

    /// Whether every word is in the fields taken together. No words match nothing.
    public func match(_ fields: [String], close: Bool = false) -> Bool {
        guard !words.isEmpty else { return false }
        let text = LocalLibrary.normalized(fields.joined(separator: " "))
        let missing = words.filter { !text.contains($0) }
        guard !missing.isEmpty else { return true }
        guard close, missing.allSatisfy({ $0.count >= Self.oneMistake }) else { return false }
        let parts = text.split { !$0.isLetter && !$0.isNumber }
        return missing.allSatisfy { word in parts.contains { Self.isClose(word, to: $0) } }
    }

    func match(_ item: MediaItem, close: Bool) -> Bool {
        match([item.title, item.artist, item.album], close: close)
    }

    /// Whether `typed` is `word`, or its beginning, with a letter or two wrong, missing, extra
    /// or swapped. The first letter must be right, which keeps unlike words apart.
    static func isClose(_ typed: String, to word: Substring) -> Bool {
        guard typed.count >= oneMistake, let first = typed.first, first == word.first else { return false }
        let allowed = typed.count >= twoMistakes ? 2 : 1
        guard word.count >= typed.count - allowed else { return false }
        let a = Array(typed), b = Array(word.prefix(typed.count + allowed))
        var beforeLast = [Int](), last = Array(0...b.count)
        for i in 1...a.count {
            var row = [i] + [Int](repeating: 0, count: b.count)
            for j in 1...b.count {
                row[j] = min(last[j] + 1, row[j - 1] + 1, last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { row[j] = min(row[j], beforeLast[j - 2] + 1) }
            }
            beforeLast = last
            last = row
        }
        return (last.min() ?? .max) <= allowed
    }
}
