import Foundation

/// A shareable text receipt of a stretch of listening: the top songs as line items with their
/// plays, then the totals (Spotify Wrapped 2026's Listening Receipts, from the phone's own plays).
public enum ListeningReceipt {
    public struct Line: Equatable, Sendable {
        public var title: String
        public var artist: String?
        public var plays: Int

        public init(title: String, artist: String?, plays: Int) {
            self.title = title
            self.artist = artist
            self.plays = plays
        }
    }

    public static let limit = 10
    static let rule = String(repeating: "-", count: 28)

    /// The receipt, or nil when nothing was played. `period` names the stretch ("Last 30 days").
    public static func text(period: String, lines: [Line], plays: Int, minutes: Int) -> String? {
        guard plays > 0, !lines.isEmpty else { return nil }
        var out = ["LISTENING RECEIPT", period.uppercased(), rule]
        for (index, line) in lines.prefix(limit).enumerated() {
            let number = String(format: "%02d", index + 1)
            let name = line.artist.map { "\(line.title) - \($0)" } ?? line.title
            out.append("\(number) \(name)")
            out.append("   x\(line.plays)")
        }
        out.append(rule)
        out.append("PLAYS \(plays)")
        out.append("MINUTES \(minutes)")
        out.append("THANK YOU FOR LISTENING")
        return out.joined(separator: "\n")
    }

    static func line(_ item: MediaItem, plays: Int) -> Line {
        Line(title: item.title, artist: item.artist.isEmpty ? nil : item.artist, plays: plays)
    }

    public static func lines(_ songs: [SongPlays]) -> [Line] {
        songs.map { line($0.item, plays: $0.plays) }
    }

    public static func lines(_ songs: [MonthSummary.Song]) -> [Line] {
        songs.map { line($0.item, plays: $0.plays) }
    }
}
