import Foundation

/// Discover (Spotify's Discover Weekly, made on the phone): YouTube Music's radios for three of
/// the songs played most in 30 days, a different three each week, without any song played
/// (history or months) or liked before.
extension Mixes {
    public static let discoverSize = 30

    /// The week a Discover mix belongs to, as "2026-W49" (it is made again in a new week).
    public static func discoverWeek(now: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)
        return String(format: "%04d-W%02d", parts.yearForWeekOfYear ?? 0, parts.weekOfYear ?? 0)
    }

    /// Three seeds from the top ten songs of 30 days, moving on by three each week.
    public static func discoverSeeds(history: [Play], now: Date, calendar: Calendar = .current) -> [MediaItem] {
        let top = ListeningStats(history: history, days: 30, now: now, calendar: calendar).topSongs.prefix(10).map(\.item)
        guard top.count >= 3 else { return [] }
        let week = calendar.component(.weekOfYear, from: now)
        let start = (week * 3) % top.count
        return (0..<3).map { top[(start + $0) % top.count] }
    }
}

extension LocalLibrary {
    /// Every song heard or liked on the phone: history, past months and liked songs.
    public var knownSongIds: Set<String> {
        var ids = Set(history.compactMap(\.item.videoId))
        ids.formUnion(liked.compactMap(\.videoId))
        for month in months + spotifyMonths {
            ids.formUnion(month.songs.compactMap(\.item.videoId))
        }
        return ids
    }
}
