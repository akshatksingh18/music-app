import Foundation

/// A playlist made from rules, kept up to date as you listen (Apple Music's and Marvis's smart
/// playlists): songs from Liked songs, songs played lately or both with your playlists, by an
/// artist, played or not played lately, played often enough, in an order, up to a limit.
public struct SmartPlaylist: Codable, Equatable, Identifiable, Sendable {
    public enum Source: String, Codable, CaseIterable, Sendable {
        case liked = "Liked songs"
        case played = "Songs played lately"
        case everything = "Liked, playlists and played"
    }

    public enum Order: String, Codable, CaseIterable, Sendable {
        case mostPlayed = "Most played"
        case recentlyPlayed = "Recently played"
        case leastRecentlyPlayed = "Least recently played"
        case newest = "Newest first"
        case title = "Title"
    }

    public var id: UUID
    public var name: String
    public var source: Source
    /// Any of the song's credited artists; empty for any artist.
    public var artist: String
    /// Words the title contains (Marvis's custom views); empty for any title.
    public var titleContains: String
    /// Only songs downloaded to the phone.
    public var downloadedOnly: Bool
    /// Played at least once in the last this many days.
    public var playedWithinDays: Int?
    /// Not played in the last this many days (never played counts).
    public var notPlayedForDays: Int?
    /// Plays in the 90 days of history kept.
    public var minimumPlays: Int
    /// Minutes a song must last at least, or stay under; a song of unknown length fits neither.
    public var minimumMinutes: Int?
    public var maximumMinutes: Int?
    /// Leaves out songs skipped often lately (`mostSkipped`).
    public var leavesOutSkipped: Bool
    public var order: Order
    /// Nil for no limit.
    public var limit: Int?

    public static let dayChoices = [7, 30, 90]
    public static let longerChoices = [3, 5, 10, 20]
    public static let shorterChoices = [3, 4, 5, 10]
    /// How far back often-skipped songs are looked for.
    static let skippedDays = 90
    public static let limitChoices = [25, 50, 100]

    public init(id: UUID = UUID(), name: String, source: Source = .liked, artist: String = "",
                titleContains: String = "", downloadedOnly: Bool = false, playedWithinDays: Int? = nil, notPlayedForDays: Int? = nil, minimumPlays: Int = 0,
                minimumMinutes: Int? = nil, maximumMinutes: Int? = nil, leavesOutSkipped: Bool = false,
                order: Order = .mostPlayed, limit: Int? = 50) {
        self.id = id
        self.name = name
        self.source = source
        self.artist = artist
        self.titleContains = titleContains
        self.downloadedOnly = downloadedOnly
        self.playedWithinDays = playedWithinDays
        self.notPlayedForDays = notPlayedForDays
        self.minimumPlays = minimumPlays
        self.minimumMinutes = minimumMinutes
        self.maximumMinutes = maximumMinutes
        self.leavesOutSkipped = leavesOutSkipped
        self.order = order
        self.limit = limit
    }

    /// Reads one saved before a rule existed (a missing rule takes its default).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? "Smart playlist"
        source = (try? container.decodeIfPresent(Source.self, forKey: .source)) ?? .liked
        artist = try container.decodeIfPresent(String.self, forKey: .artist) ?? ""
        titleContains = try container.decodeIfPresent(String.self, forKey: .titleContains) ?? ""
        downloadedOnly = try container.decodeIfPresent(Bool.self, forKey: .downloadedOnly) ?? false
        playedWithinDays = try container.decodeIfPresent(Int.self, forKey: .playedWithinDays)
        notPlayedForDays = try container.decodeIfPresent(Int.self, forKey: .notPlayedForDays)
        minimumPlays = try container.decodeIfPresent(Int.self, forKey: .minimumPlays) ?? 0
        minimumMinutes = try container.decodeIfPresent(Int.self, forKey: .minimumMinutes)
        maximumMinutes = try container.decodeIfPresent(Int.self, forKey: .maximumMinutes)
        leavesOutSkipped = try container.decodeIfPresent(Bool.self, forKey: .leavesOutSkipped) ?? false
        order = (try? container.decodeIfPresent(Order.self, forKey: .order)) ?? .mostPlayed
        limit = try container.decodeIfPresent(Int.self, forKey: .limit)
    }

    /// The rules in a line: "Liked songs · by Amy · not played in 30 days · most played · up to 50".
    public var summary: String {
        var parts = [source.rawValue]
        let artist = artist.trimmingCharacters(in: .whitespaces)
        if !artist.isEmpty { parts.append("by \(artist)") }
        let words = titleContains.trimmingCharacters(in: .whitespaces)
        if !words.isEmpty { parts.append("title has \"\(words)\"") }
        if downloadedOnly { parts.append("downloaded") }
        if let days = playedWithinDays { parts.append("played in \(days) days") }
        if let days = notPlayedForDays { parts.append("not played in \(days) days") }
        if minimumPlays > 0 { parts.append("\(minimumPlays)+ plays") }
        if let minutes = minimumMinutes { parts.append("\(minutes) min or longer") }
        if let minutes = maximumMinutes { parts.append("under \(minutes) min") }
        if leavesOutSkipped { parts.append("not skipped often") }
        parts.append(order.rawValue.lowercased())
        parts.append(limit.map { "up to \($0)" } ?? "no limit")
        return parts.joined(separator: " · ")
    }
}

extension SmartPlaylist {
    /// The same rules under a new id, named "<name> copy", to save as another smart playlist.
    public func copy() -> SmartPlaylist {
        var copy = self
        copy.id = UUID()
        copy.name = name + " copy"
        return copy
    }
}

extension LocalLibrary {
    /// The songs a smart playlist's rules pick now, playable ones only. `isDownloaded` answers
    /// the Downloaded only rule (without it, that rule picks every song).
    public func songs(of smart: SmartPlaylist, now: Date, isDownloaded: ((String) -> Bool)? = nil) -> [MediaItem] {
        var plays: [String: (count: Int, last: Date)] = [:]
        for play in history {
            guard let id = play.item.videoId else { continue }
            let entry = plays[id]
            plays[id] = ((entry?.count ?? 0) + 1, max(entry?.last ?? .distantPast, play.at))
        }
        let played = history.map(\.item)
        let candidates: [MediaItem] = switch smart.source {
        case .liked: liked
        case .played: played
        case .everything: liked + playlists.flatMap(\.items) + played
        }
        func since(_ days: Int) -> Date { now.addingTimeInterval(-Double(days) * 86_400) }
        var seen = Set<String>()
        let wanted = Self.normalized(smart.artist)
        let words = smart.titleContains.trimmingCharacters(in: .whitespaces)
        let skipped = smart.leavesOutSkipped
            ? Set(mostSkipped(days: SmartPlaylist.skippedDays, now: now).compactMap(\.item.videoId)) : []
        let picked = playable(candidates).filter { item in
            guard let id = item.videoId, seen.insert(id).inserted else { return false }
            if !wanted.isEmpty, !Self.isBy(item, artist: wanted, id: nil) { return false }
            if !words.isEmpty, item.title.range(of: words, options: [.caseInsensitive, .diacriticInsensitive]) == nil { return false }
            if smart.downloadedOnly, let isDownloaded, !isDownloaded(id) { return false }
            if skipped.contains(id) { return false }
            if smart.minimumMinutes != nil || smart.maximumMinutes != nil {
                guard let length = item.duration, length > 0 else { return false }
                if let minutes = smart.minimumMinutes, length < Double(minutes) * 60 { return false }
                if let minutes = smart.maximumMinutes, length >= Double(minutes) * 60 { return false }
            }
            let entry = plays[id]
            if let days = smart.playedWithinDays, (entry?.last ?? .distantPast) < since(days) { return false }
            if let days = smart.notPlayedForDays, let last = entry?.last, last >= since(days) { return false }
            return (entry?.count ?? 0) >= smart.minimumPlays
        }
        // Lower keys first; the sort is stable, so ties keep the source's order.
        let key: ((count: Int, last: Date)?) -> Double? = switch smart.order {
        case .newest, .title: { _ in nil }
        case .mostPlayed: { -Double($0?.count ?? 0) }
        case .recentlyPlayed: { -($0?.last ?? .distantPast).timeIntervalSinceReferenceDate }
        case .leastRecentlyPlayed: { ($0?.last ?? .distantPast).timeIntervalSinceReferenceDate }
        }
        let ordered: [MediaItem] = if smart.order == .title {
            picked.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        } else {
            picked.enumerated()
                .map { (offset: $0.offset, item: $0.element, key: key(plays[$0.element.videoId ?? ""]) ?? 0) }
                .sorted { ($0.key, $0.offset) < ($1.key, $1.offset) }
                .map(\.item)
        }
        return smart.limit.map { Array(ordered.prefix($0)) } ?? ordered
    }

    /// A smart playlist by id, if it still exists.
    public func smartPlaylist(_ id: UUID) -> SmartPlaylist? {
        smartPlaylists.first { $0.id == id }
    }

    @discardableResult
    public mutating func addSmartPlaylist(_ smart: SmartPlaylist) -> UUID {
        var smart = smart
        smart.name = smart.name.trimmingCharacters(in: .whitespaces)
        if smart.name.isEmpty { smart.name = "Smart playlist" }
        if let index = smartPlaylists.firstIndex(where: { $0.id == smart.id }) {
            smartPlaylists[index] = smart
        } else {
            smartPlaylists.append(smart)
        }
        return smart.id
    }

    public mutating func deleteSmartPlaylist(_ id: UUID) {
        smartPlaylists.removeAll { $0.id == id }
    }
}
