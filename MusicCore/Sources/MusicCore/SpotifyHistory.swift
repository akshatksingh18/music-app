import Foundation

/// One play from a Spotify data export's listening history.
public struct SpotifyListen: Hashable, Sendable {
    public var track: SpotifyTrack
    /// When it stopped playing.
    public var at: Date
    public var seconds: Double

    public init(track: SpotifyTrack, at: Date, seconds: Double) {
        self.track = track
        self.at = at
        self.seconds = seconds
    }
}

/// Spotify's listening history as months, so Stats, Months and Your year cover the years before
/// this app. Reads both kinds of history file: the account data export's
/// `StreamingHistory_music_N.json` (`endTime`, `trackName`, `artistName`, `msPlayed`) and the
/// extended history's `Streaming_History_Audio_….json` (`ts`, `master_metadata_track_name`,
/// `master_metadata_album_artist_name`, `ms_played`). Podcasts and plays under 30 s are left out,
/// as the app counts its own plays (`ListenRule`).
public enum SpotifyHistory {
    public static let minimumSeconds: Double = 30
    /// Each month's most played songs looked up on YouTube Music, so they can play.
    public static let matchedPerMonth = 10

    static func listen(_ entry: [String: Any]) -> SpotifyListen? {
        let extended = entry["ts"] != nil || entry["ms_played"] != nil
        let title = extended ? entry["master_metadata_track_name"] : entry["trackName"]
        let artist = extended ? entry["master_metadata_album_artist_name"] : entry["artistName"]
        let album = extended ? entry["master_metadata_album_album_name"] : nil
        guard let track = SpotifyExport.track(title: title, artist: artist, album: album) else { return nil }
        let seconds = number(extended ? entry["ms_played"] : entry["msPlayed"]) / 1000
        guard seconds >= minimumSeconds else { return nil }
        let stamp = (extended ? entry["ts"] : entry["endTime"]) as? String ?? ""
        guard let date = extended ? isoDate(stamp) : minuteDate(stamp) else { return nil }
        return SpotifyListen(track: track, at: date, seconds: seconds)
    }

    /// A JSON number, however the platform's JSONSerialization hands it over.
    private static func number(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return 0
    }

    private static func isoDate(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }

    /// "2024-03-01 13:45", in UTC.
    private static func minuteDate(_ text: String) -> Date? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)
    }

    /// The listens as months: plays, minutes listened, top songs and artists.
    public static func months(_ listens: [SpotifyListen], calendar: Calendar = .current) -> [MonthSummary] {
        let byMonth = Dictionary(grouping: listens) { MonthSummary.key(of: $0.at, calendar: calendar) }
        // Years of history repeat the same songs: work out each song's key once.
        var keys: [SpotifyTrack: String] = [:]
        for listen in listens where keys[listen.track] == nil { keys[listen.track] = key(listen.track) }
        return byMonth.map { month, plays in
            var summary = MonthSummary(month: month)
            summary.plays = plays.count
            summary.seconds = plays.reduce(0) { $0 + $1.seconds }
            summary.days = MonthSummary.adding(plays.map { (at: $0.at, seconds: $0.seconds) }, to: [], calendar: calendar)
            var songs: [String: MonthSummary.Song] = [:]
            var artists: [String: MonthSummary.Artist] = [:]
            for play in plays {
                let item = MediaItem(kind: .song, title: play.track.title, artist: play.track.artist, album: play.track.album)
                songs[keys[play.track] ?? key(play.track), default: MonthSummary.Song(item: item, plays: 0)].plays += 1
                let name = LocalLibrary.mainArtist(of: item)
                let artistKey = LocalLibrary.normalized(name)
                if !artistKey.isEmpty { artists[artistKey, default: MonthSummary.Artist(name: name, plays: 0)].plays += 1 }
            }
            summary.songs = MonthSummary.ranked(Array(songs.values))
            summary.artists = MonthSummary.ranked(Array(artists.values))
            return summary
        }
        .sorted { $0.month > $1.month }
    }

    /// The songs to look up: each month's top ones not yet matched, each once, most played first.
    public static func tracksToMatch(_ months: [MonthSummary], perMonth: Int = matchedPerMonth) -> [SpotifyTrack] {
        var seen = Set<String>()
        var tracks: [SpotifyTrack] = []
        for month in months {
            for song in month.songs.prefix(perMonth) where song.item.videoId == nil {
                let track = SpotifyTrack(title: song.item.title, artist: song.item.artist, album: song.item.album)
                if seen.insert(key(track)).inserted { tracks.append(track) }
            }
        }
        return tracks
    }

    /// The months with matched songs swapped for their YouTube Music songs (plays kept).
    public static func applying(_ matches: [SpotifyTrack: MediaItem], to months: [MonthSummary]) -> [MonthSummary] {
        let byKey = Dictionary(matches.map { (key($0.key), $0.value) }, uniquingKeysWith: { first, _ in first })
        return months.map { month in
            var month = month
            month.songs = month.songs.map { song in
                guard song.item.videoId == nil,
                      let found = byKey[key(SpotifyTrack(title: song.item.title, artist: song.item.artist))] else { return song }
                return MonthSummary.Song(item: found, plays: song.plays)
            }
            return month
        }
    }

    static func key(_ track: SpotifyTrack) -> String {
        SpotifyExport.normalized(track.title) + "|" + SpotifyExport.normalized(track.artist)
    }
}

extension MonthSummary {
    static func ranked(_ songs: [Song]) -> [Song] {
        Array(songs.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.item.title < $1.item.title }.prefix(songLimit))
    }

    static func ranked(_ artists: [Artist]) -> [Artist] {
        Array(artists.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.name < $1.name }.prefix(artistLimit))
    }

    /// Adds another summary of the same month (the app's plays and Spotify's).
    mutating func merge(_ other: MonthSummary) {
        if plays == 0 { first = other.first } else if other.plays > 0 { first = Self.earlier(first, other.first) }
        if plays == 0 { days = other.days } else if other.plays > 0 { days = Self.combined(days, other.days) }
        plays += other.plays
        seconds += other.seconds
        var songTotals = Dictionary(songs.map { ($0.item.videoId ?? $0.item.id, $0) }, uniquingKeysWith: { a, _ in a })
        for song in other.songs {
            songTotals[song.item.videoId ?? song.item.id, default: Song(item: song.item, plays: 0)].plays += song.plays
        }
        var artistTotals = Dictionary(artists.map { (LocalLibrary.normalized($0.name), $0) }, uniquingKeysWith: { a, _ in a })
        for artist in other.artists {
            artistTotals[LocalLibrary.normalized(artist.name), default: Artist(name: artist.name, plays: 0)].plays += artist.plays
        }
        songs = Self.ranked(Array(songTotals.values))
        artists = Self.ranked(Array(artistTotals.values))
    }
}

extension LocalLibrary {
    /// Keeps Spotify's months, replacing any month the new import also has (so importing the
    /// same files again counts nothing twice).
    public mutating func importSpotifyMonths(_ new: [MonthSummary]) {
        let replaced = Set(new.map(\.month))
        spotifyMonths = (spotifyMonths.filter { !replaced.contains($0.month) } + new).sorted { $0.month > $1.month }
    }

    public mutating func applySpotifyMatches(_ matches: [SpotifyTrack: MediaItem]) {
        spotifyMonths = SpotifyHistory.applying(matches, to: spotifyMonths)
    }
}
