import Foundation

/// One of the years-ago cards on Home: a month's top songs some years back.
public struct YearsAgo: Equatable, Sendable {
    public var years: Int
    public var month: MonthSummary

    /// "A year ago", "2 years ago".
    public var title: String { years == 1 ? "A year ago" : "\(years) years ago" }
}

extension LocalLibrary {
    /// Artists first heard in the last `days` days, by main artist: played then, with no earlier
    /// play in the history or any month kept (older months, a Spotify import). Most played
    /// first. Empty while there is nothing earlier to compare with.
    public func newArtists(days: Int, now: Date, calendar: Calendar = .current, limit: Int = 25) -> [ArtistPlays] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: today) else { return [] }
        var earlier = Set<String>()
        for play in history where play.at < start {
            earlier.insert(Self.normalized(Self.mainArtist(of: play.item)))
        }
        for month in months + spotifyMonths {
            for artist in month.artists {
                earlier.insert(Self.normalized(Self.mainArtist(of: MediaItem(kind: .song, title: "", artist: artist.name))))
            }
            for song in month.songs { earlier.insert(Self.normalized(Self.mainArtist(of: song.item))) }
        }
        earlier.remove("")
        guard !earlier.isEmpty else { return [] }
        var order: [String] = []
        var found: [String: ArtistPlays] = [:]
        // History is newest first; the newest play gives the artwork.
        for play in history where play.at >= start && play.at <= now {
            let name = Self.mainArtist(of: play.item)
            let key = Self.normalized(name)
            guard !key.isEmpty, !earlier.contains(key) else { continue }
            if found[key] == nil {
                found[key] = ArtistPlays(name: name, plays: 0, sample: play.item)
                order.append(key)
            }
            found[key]?.plays += 1
        }
        return order.enumerated()
            .sorted { found[$0.element]!.plays != found[$1.element]!.plays ? found[$0.element]!.plays > found[$1.element]!.plays : $0.offset < $1.offset }
            .prefix(limit)
            .compactMap { found[$0.element] }
    }

    /// Songs first played in the last `days` days: no earlier play in the history and no place
    /// in a kept month's top songs (older months, a Spotify import); one liked since still
    /// counts. Most played first, then the newest find. Empty while there is nothing earlier
    /// to compare with.
    public func newSongs(days: Int, now: Date, calendar: Calendar = .current, limit: Int = 50) -> [SongPlays] {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(max(days, 1) - 1), to: today) else { return [] }
        var earlier = Set(history.filter { $0.at < start }.compactMap(\.item.videoId))
        for month in months + spotifyMonths {
            earlier.formUnion(month.songs.compactMap(\.item.videoId))
        }
        guard !earlier.isEmpty else { return [] }
        var order: [String] = []
        var found: [String: SongPlays] = [:]
        for play in history where play.at >= start && play.at <= now {
            guard let id = play.item.videoId, !earlier.contains(id) else { continue }
            if found[id] == nil {
                found[id] = SongPlays(item: play.item, plays: 0)
                order.append(id)
            }
            found[id]?.plays += 1
        }
        return order.enumerated()
            .sorted { found[$0.element]!.plays != found[$1.element]!.plays ? found[$0.element]!.plays > found[$1.element]!.plays : $0.offset < $1.offset }
            .prefix(limit)
            .compactMap { found[$0.element] }
    }

    /// This month one to `maxYears` years back, each with songs (the app's own months or a
    /// Spotify import), nearest first: Home's "A year ago" and "N years ago" cards.
    public func yearsAgo(now: Date, maxYears: Int = 5, calendar: Calendar = .current) -> [YearsAgo] {
        let months = listeningMonths(calendar: calendar)
        return (1...max(maxYears, 1)).compactMap { years in
            guard let then = calendar.date(byAdding: .year, value: -years, to: now) else { return nil }
            let key = MonthSummary.key(of: then, calendar: calendar)
            return months.first { $0.month == key && !$0.songs.isEmpty }.map { YearsAgo(years: years, month: $0) }
        }
    }
}
