import Foundation

/// A song and how often it was played.
public struct SongPlays: Hashable, Sendable, Identifiable {
    public var item: MediaItem
    public var plays: Int

    public var id: String { item.id }
}

/// Plays on one calendar day.
public struct DayPlays: Hashable, Sendable, Identifiable {
    public var day: Date
    public var plays: Int
    public var minutes: Int

    public var id: Date { day }
}

/// Listening numbers worked out from the history kept on the phone.
public struct ListeningStats: Hashable, Sendable {
    /// A song with no known length counts as this many seconds.
    public static let assumedSeconds: TimeInterval = 210

    public var plays = 0
    public var minutes = 0
    public var topSongs: [SongPlays] = []
    public var topArtists: [ArtistPlays] = []
    /// One entry per day of the period, oldest first, days without plays included.
    public var days: [DayPlays] = []
    /// Days in a row with at least one play, ending today (or yesterday, before today's first play).
    public var streak = 0
    /// The hour of the day (0–23) with the most plays, if there were any.
    public var busiestHour: Int?
    /// Different artists played in the period.
    public var artistCount = 0

    public init() {}

    /// Stats for the `days` days ending today. `history` is newest first, as `LocalLibrary` keeps it.
    public init(history: [Play], days count: Int, now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(max(count, 1) - 1), to: today) else { return }
        let period = history.filter { $0.at >= start && $0.at <= now }

        plays = period.count
        minutes = Int((period.reduce(0) { $0 + ($1.item.duration ?? Self.assumedSeconds) } / 60).rounded())

        var songCounts: [String: (Int, MediaItem)] = [:]
        var songOrder: [String] = []
        var hours = [Int](repeating: 0, count: 24)
        for play in period {
            let key = play.item.videoId ?? play.item.id
            if let existing = songCounts[key] {
                songCounts[key] = (existing.0 + 1, existing.1)
            } else {
                songCounts[key] = (1, play.item)
                songOrder.append(key)
            }
            hours[calendar.component(.hour, from: play.at)] += 1
        }
        topSongs = songOrder.enumerated()
            .sorted { lhs, rhs in
                let left = songCounts[lhs.element]!.0, right = songCounts[rhs.element]!.0
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .prefix(25)
            .map { SongPlays(item: songCounts[$0.element]!.1, plays: songCounts[$0.element]!.0) }

        var periodLibrary = LocalLibrary()
        periodLibrary.history = period
        topArtists = periodLibrary.topArtists(limit: 10)
        artistCount = Set(period.map { $0.item.artist.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }).count
        if let most = hours.max(), most > 0 { busiestHour = hours.firstIndex(of: most) }

        days = (0..<max(count, 1)).compactMap { offset -> DayPlays? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start),
                  let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            let onDay = period.filter { $0.at >= day && $0.at < next }
            let seconds = onDay.reduce(0) { $0 + ($1.item.duration ?? Self.assumedSeconds) }
            return DayPlays(day: day, plays: onDay.count, minutes: Int((seconds / 60).rounded()))
        }
        streak = Self.streak(history: history, now: now, calendar: calendar)
    }

    static func streak(history: [Play], now: Date, calendar: Calendar) -> Int {
        let playedDays = Set(history.map { calendar.startOfDay(for: $0.at) })
        var day = calendar.startOfDay(for: now)
        if !playedDays.contains(day) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day), playedDays.contains(yesterday) else { return 0 }
            day = yesterday
        }
        var count = 0
        while playedDays.contains(day) {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

/// Lists made from the phone's history for Home's "Made for you".
public enum Mixes {
    /// The songs played most in the last 30 days (at least twice each), most first.
    public static func onRepeat(history: [Play], now: Date, limit: Int = 30) -> [MediaItem] {
        ListeningStats(history: history, days: 30, now: now).topSongs
            .filter { $0.plays >= 2 }
            .prefix(limit)
            .map(\.item)
    }

    /// Songs played often before, but not in the last 14 days: most played first.
    public static func rediscover(history: [Play], now: Date, limit: Int = 30) -> [MediaItem] {
        let recentCutoff = now.addingTimeInterval(-14 * 86_400)
        let recent = Set(history.filter { $0.at >= recentCutoff }.compactMap(\.item.videoId))
        var counts: [String: (Int, MediaItem)] = [:]
        var order: [String] = []
        for play in history where play.at < recentCutoff {
            guard let id = play.item.videoId, !recent.contains(id) else { continue }
            if let existing = counts[id] {
                counts[id] = (existing.0 + 1, existing.1)
            } else {
                counts[id] = (1, play.item)
                order.append(id)
            }
        }
        return order.enumerated()
            .sorted { counts[$0.element]!.0 != counts[$1.element]!.0 ? counts[$0.element]!.0 > counts[$1.element]!.0 : $0.offset < $1.offset }
            .prefix(limit)
            .map { counts[$0.element]!.1 }
    }

    /// One radio per artist played most in the last 30 days, seeded by that artist's most played
    /// song: YouTube Music builds the rest.
    public static func artistRadios(history: [Play], now: Date, limit: Int = 4) -> [MediaItem] {
        let stats = ListeningStats(history: history, days: 30, now: now)
        return stats.topArtists.prefix(limit).compactMap { artist -> MediaItem? in
            guard let seed = stats.topSongs.first(where: { $0.item.artist == artist.name })?.item ?? Optional(artist.sample),
                  let videoId = seed.videoId, let radio = seed.radioPlaylistId else { return nil }
            return MediaItem(
                kind: .playlist, title: "\(artist.name) mix", subtitle: "Starts with \(seed.title)", artist: artist.name,
                thumbnail: seed.thumbnail, videoId: videoId, playlistId: radio, artistId: seed.artistId)
        }
    }

    /// Songs played recently, newest first, each once.
    public static func recentlyPlayed(history: [Play], limit: Int = 20) -> [MediaItem] {
        var seen = Set<String>()
        var result: [MediaItem] = []
        for play in history {
            let key = play.item.videoId ?? play.item.id
            guard seen.insert(key).inserted else { continue }
            result.append(play.item)
            if result.count == limit { break }
        }
        return result
    }
}
