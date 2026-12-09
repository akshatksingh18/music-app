import Foundation

/// Sharing lyrics as a card, Spotify-style: Akshat picks up to five lines in a row, and the card
/// takes a dark shade of the artwork's colour behind white text.
public enum LyricsShare {
    public static let maxLines = 5

    /// The lines that can be picked: timed lines, else the plain text's lines, without blanks.
    public static func lines(synced: SyncedLyrics?, plain: String?) -> [String] {
        let raw = synced?.lines.map(\.text) ?? (plain ?? "").components(separatedBy: .newlines)
        return raw.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    /// The lines picked at first: the one being sung (its place among the non-blank lines), else
    /// the first line.
    public static func initialSelection(synced: SyncedLyrics?, position: TimeInterval?, count: Int) -> ClosedRange<Int>? {
        guard count > 0 else { return nil }
        guard let synced, let position, let current = synced.lineIndex(at: position) else { return 0...0 }
        let shown = synced.lines.prefix(current + 1).filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }.count
        let index = min(max(shown - 1, 0), count - 1)
        return index...index
    }

    /// Tapping a line: a line next to the picked ones joins them (up to `maxLines`), an end line
    /// leaves them, and any other line starts again from itself.
    public static func toggle(_ index: Int, in selection: ClosedRange<Int>?) -> ClosedRange<Int>? {
        guard let selection else { return index...index }
        if selection.count == 1, selection.lowerBound == index { return nil }
        if selection.contains(index) {
            if index == selection.lowerBound { return (index + 1)...selection.upperBound }
            if index == selection.upperBound { return selection.lowerBound...(index - 1) }
            return index...index
        }
        if selection.count < maxLines {
            if index == selection.lowerBound - 1 { return index...selection.upperBound }
            if index == selection.upperBound + 1 { return selection.lowerBound...index }
        }
        return index...index
    }

    /// The card's background from the artwork's average colour (0–1 components): kept dark
    /// enough for white text (relative luminance at most 0.18) and not black (at least 0.04).
    public static func cardColor(red: Double, green: Double, blue: Double) -> (red: Double, green: Double, blue: Double) {
        var color = [red, green, blue].map { min(max($0, 0), 1) }
        let luminance = 0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]
        if luminance > 0.18 {
            color = color.map { $0 * 0.18 / luminance }
        } else if luminance < 0.04 {
            // Near-black or grey artwork: a dark version of the app's teal.
            color = [0.0, 0.16, 0.16]
        }
        return (color[0], color[1], color[2])
    }
}
