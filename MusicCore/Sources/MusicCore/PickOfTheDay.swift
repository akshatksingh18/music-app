import Foundation

extension Mixes {
    /// Home's Pick of the day (Marvis Pro's): one liked song, the same all day and a new one
    /// the next, preferring songs not played in the 14 days before today. Plays from today do
    /// not change it; nil under five liked songs.
    public static func pickOfTheDay(liked: [MediaItem], history: [Play], now: Date,
                                    calendar: Calendar = .current) -> MediaItem? {
        var seen = Set<String>()
        // Sorted by id so that liking or unliking one song rarely moves the day's pick.
        let songs = liked.filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
            .sorted { ($0.videoId ?? "") < ($1.videoId ?? "") }
        guard songs.count >= 5,
              let day = calendar.ordinality(of: .day, in: .era, for: now) else { return nil }
        let today = calendar.startOfDay(for: now)
        let since = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        let recent = Set(history.filter { $0.at >= since && $0.at < today }.compactMap { $0.item.videoId })
        let rested = songs.filter { !recent.contains($0.videoId ?? "") }
        let pool = rested.count >= 2 ? rested : songs
        return pool[Int(mixed(UInt64(day)) % UInt64(pool.count))]
    }

    /// SplitMix64's finaliser: neighbouring days land far apart (Swift's `Hasher` changes per launch).
    static func mixed(_ value: UInt64) -> UInt64 {
        var z = value &+ 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
