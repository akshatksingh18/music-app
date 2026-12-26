import Foundation

/// Finds songs by words sung in them, among lyrics already on the phone.
public enum LyricsSearch {
    public struct Song: Sendable {
        public let item: MediaItem
        let lines: [String]
        let plain: [String]
        /// Every line in one, to pass over most songs at once.
        let whole: String

        public init(item: MediaItem, lines: [String]) {
            self.item = item
            let kept = lines.map { ($0, LyricsSearch.plain($0)) }.filter { !$0.1.isEmpty }
            self.lines = kept.map(\.0)
            plain = kept.map(\.1)
            whole = " " + plain.joined(separator: " ")
        }
    }

    public struct Found: Identifiable, Equatable, Sendable {
        public let item: MediaItem
        /// The line as it is sung.
        public let line: String
        public var id: String { item.id }
    }

    /// The songs with these words in a row, in one line or over two. One short word finds nothing:
    /// it is in nearly every song.
    public static func find(_ query: String, in songs: [Song], limit: Int = 20) -> [Found] {
        let wanted = plain(query)
        guard wanted.contains(" ") || wanted.count >= 4 else { return [] }
        return Array(songs.lazy.filter { $0.whole.contains(" " + wanted) }.compactMap { song in
            song.plain.indices.first { index in
                let next = index + 1 < song.plain.count ? " " + song.plain[index + 1] : ""
                let own = " " + song.plain[index], both = own + next
                // Over two lines, it has to begin in this one.
                guard let place = both.range(of: " " + wanted) else { return false }
                return both.distance(from: both.startIndex, to: place.lowerBound) < own.count
            }
            .map { Found(item: song.item, line: song.lines[$0]) }
        }
        .prefix(limit))
    }

    /// Lower case, without accents or punctuation ("Don't" and "dont" are the same).
    static func plain(_ text: String) -> String {
        let folded = LocalLibrary.normalized(text).filter { $0 != "'" && $0 != "\u{2019}" }
        return folded.split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }
}
