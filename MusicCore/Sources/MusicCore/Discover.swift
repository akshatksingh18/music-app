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

    /// Three seeds from the top ten songs of 30 days, moving on by three each week; each round of
    /// New picks (Deezer's Flow Tuner) moves on by three more. A `leading` song (Grow Discover
    /// from this, Spotify's Discover Weekly controls) comes first, before two of those.
    public static func discoverSeeds(history: [Play], now: Date, round: Int = 0, leading: MediaItem? = nil,
                                     calendar: Calendar = .current) -> [MediaItem] {
        var top = ListeningStats(history: history, days: 30, now: now, calendar: calendar).topSongs.prefix(10).map { $0.item }
        if let leading, let id = leading.videoId { top.removeAll { $0.videoId == id } }
        guard top.count >= 3 || (leading?.videoId != nil && !top.isEmpty) else { return [] }
        let week = calendar.component(.weekOfYear, from: now)
        let start = ((week + Swift.max(0, round)) * 3) % top.count
        let rotation = (0..<Swift.min(3, top.count)).map { top[(start + $0) % top.count] }
        guard let leading, leading.videoId != nil else { return rotation }
        return [leading] + rotation.prefix(2)
    }

    /// "Based on A, B and C": the songs a Discover mix grew from.
    public static func discoverBasis(_ seeds: [MediaItem]) -> String? {
        let titles = seeds.map { $0.title }.filter { !$0.isEmpty }
        guard let last = titles.last else { return nil }
        let rest = titles.dropLast()
        return "Based on " + (rest.isEmpty ? last : rest.joined(separator: ", ") + " and " + last)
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
