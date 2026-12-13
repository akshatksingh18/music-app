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

/// A list songs played from, with how many plays it gave (Wrapped's Top Playlists).
public struct SourcePlays: Hashable, Sendable, Identifiable {
    public var name: String
    public var plays: Int

    public var id: String { name }

    /// The five lists played from most, most first; a tie goes to the one played more recently.
    static func top(of period: [Play], limit: Int = 5) -> [SourcePlays] {
        var found: [SourcePlays] = []
        var index: [String: Int] = [:]
        for play in period {
            guard let name = play.from?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { continue }
            if let at = index[name] {
                found[at].plays += 1
            } else {
                index[name] = found.count
                found.append(SourcePlays(name: name, plays: 1))
            }
        }
        // `found` is newest first, so on a tie the earlier one was played more recently.
        return Array(found.enumerated()
            .sorted { $0.element.plays != $1.element.plays ? $0.element.plays > $1.element.plays : $0.offset < $1.offset }
            .map(\.element)
            .prefix(limit))
    }
}

/// Listening numbers worked out from the history kept on the phone.
public struct ListeningStats: Hashable, Sendable {
    /// A song with no known length counts as this many seconds.
    public static let assumedSeconds: TimeInterval = 210

    public var plays = 0
    public var minutes = 0
    /// The 50 songs played most in the period, most first.
    public var topSongs: [SongPlays] = []
    /// The 25 artists played most in the period, most first.
    public var topArtists: [ArtistPlays] = []
    /// Albums played most (songs with an album name), most first.
    public var topAlbums: [AlbumPlays] = []
    /// The lists played from most (`Play.from`), most first.
    public var topSources: [SourcePlays] = []
    /// One entry per day of the period, oldest first, days without plays included.
    public var days: [DayPlays] = []
    /// Days in a row with at least one play, ending today (or yesterday, before today's first play).
    public var streak = 0
    /// The hour of the day (0–23) with the most plays, if there were any.
    public var busiestHour: Int?
    /// Plays in each hour of the day (0–23) over the period.
    public var hours = [Int](repeating: 0, count: 24)
    /// Plays on each day of the week, Sunday first (the calendar's weekday 1–7, less one).
    public var weekdays = [Int](repeating: 0, count: 7)
    /// The weekday (1 Sunday … 7 Saturday) with the most plays, over 14 days or more.
    public var busiestWeekday: Int?
    /// Different artists played in the period.
    public var artistCount = 0
    /// The top artist's share of the plays, in percent, from 10 plays up.
    public var topArtistShare: Int?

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
        for play in period {
            let key = play.item.videoId ?? play.item.id
            if let existing = songCounts[key] {
                songCounts[key] = (existing.0 + 1, existing.1)
            } else {
                songCounts[key] = (1, play.item)
                songOrder.append(key)
            }
            hours[calendar.component(.hour, from: play.at)] += 1
            weekdays[calendar.component(.weekday, from: play.at) - 1] += 1
        }
        topSongs = songOrder.enumerated()
            .sorted { lhs, rhs in
                let left = songCounts[lhs.element]!.0, right = songCounts[rhs.element]!.0
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .prefix(50)
            .map { SongPlays(item: songCounts[$0.element]!.1, plays: songCounts[$0.element]!.0) }

        topAlbums = AlbumPlays.top(of: period)
        topSources = SourcePlays.top(of: period)

        var periodLibrary = LocalLibrary()
        periodLibrary.history = period
        topArtists = periodLibrary.topArtists(limit: 25)
        topArtistShare = MonthSummary.share(of: topArtists.first?.plays, in: plays)
        artistCount = Set(period.map { $0.item.artist.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }).count
        if let most = hours.max(), most > 0 { busiestHour = hours.firstIndex(of: most) }
        if count >= 14, let most = weekdays.max(), most > 0 { busiestWeekday = weekdays.firstIndex(of: most).map { $0 + 1 } }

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
    /// The download list ID of On repeat kept downloaded (Smart downloads): songs that join it
    /// download too.
    public static let onRepeatListId = "smart:onrepeat"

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

    /// Songs played around this time of day (two hours either side) over the last 30 days, most
    /// played first, with a name for the part of the day. Nil with fewer than five songs.
    public static func forThisTime(history: [Play], now: Date, calendar: Calendar = .current, limit: Int = 40)
        -> (title: String, items: [MediaItem])? {
        let hour = calendar.component(.hour, from: now)
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        let nearby = history.filter { play in
            guard play.at >= cutoff else { return false }
            let distance = abs(calendar.component(.hour, from: play.at) - hour)
            return min(distance, 24 - distance) <= 2
        }
        var counts: [String: (Int, MediaItem)] = [:]
        var order: [String] = []
        for play in nearby {
            guard let id = play.item.videoId else { continue }
            if let existing = counts[id] {
                counts[id] = (existing.0 + 1, existing.1)
            } else {
                counts[id] = (1, play.item)
                order.append(id)
            }
        }
        guard order.count >= 5 else { return nil }
        let items = order.enumerated()
            .sorted { counts[$0.element]!.0 != counts[$1.element]!.0 ? counts[$0.element]!.0 > counts[$1.element]!.0 : $0.offset < $1.offset }
            .prefix(limit)
            .map { counts[$0.element]!.1 }
        return (partOfDay(hour) + " mix", items)
    }

    static func partOfDay(_ hour: Int) -> String {
        switch hour {
        case 5..<12: "Morning"
        case 12..<17: "Afternoon"
        case 17..<22: "Evening"
        default: "Late night"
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

extension ListeningStats {
    /// The artist's place among the top artists (1 is first), by main artist, so a song
    /// credited "Amy & Zed" counts toward Amy's place; nil when not among them.
    public func rank(ofArtist name: String) -> Int? {
        let wanted = LocalLibrary.normalized(name)
        guard !wanted.isEmpty else { return nil }
        return topArtists.firstIndex { LocalLibrary.normalized(LocalLibrary.mainArtist(of: $0.sample)) == wanted }.map { $0 + 1 }
    }
}

/// The last seven days against the seven before them.
public struct WeeklyRecap: Hashable, Sendable {
    public var minutes: Int
    public var previousMinutes: Int
    public var plays: Int
    public var topSong: SongPlays?
    public var topArtist: ArtistPlays?
    /// Artists first played this week (never in the history before it).
    public var newArtists: [String]
    /// Songs first played this week (none in the history before it).
    public var newSongs: Int
    public var streak: Int

    /// Change in minutes against the week before, in percent; nil when that week had none.
    public var change: Int? {
        guard previousMinutes > 0 else { return nil }
        return Int((Double(minutes - previousMinutes) / Double(previousMinutes) * 100).rounded())
    }

    public init(history: [Play], now: Date, calendar: Calendar = .current) {
        let week = ListeningStats(history: history, days: 7, now: now, calendar: calendar)
        let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: now)) ?? now
        let earlier = history.filter { $0.at < start }
        let lastWeekEnd = start.addingTimeInterval(-1)
        let previous = ListeningStats(history: earlier, days: 7, now: lastWeekEnd, calendar: calendar)
        minutes = week.minutes
        previousMinutes = previous.minutes
        plays = week.plays
        topSong = week.topSongs.first
        topArtist = week.topArtists.first
        streak = week.streak
        let knownSongs = Set(earlier.compactMap(\.item.videoId))
        // With nothing before the week, every song would count.
        newSongs = knownSongs.isEmpty ? 0 : Set(history.filter { $0.at >= start && $0.at <= now }.compactMap(\.item.videoId))
            .subtracting(knownSongs).count
        let known = Set(earlier.map { $0.item.artist.trimmingCharacters(in: .whitespaces) })
        var seen = Set<String>()
        newArtists = history.filter { $0.at >= start && $0.at <= now }
            .reversed()
            .map { $0.item.artist.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !known.contains($0) && seen.insert($0).inserted }
    }
}
