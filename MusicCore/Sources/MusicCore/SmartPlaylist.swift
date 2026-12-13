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
    /// Played at least once in the last this many days.
    public var playedWithinDays: Int?
    /// Not played in the last this many days (never played counts).
    public var notPlayedForDays: Int?
    /// Plays in the 90 days of history kept.
    public var minimumPlays: Int
    public var order: Order
    /// Nil for no limit.
    public var limit: Int?

    public static let dayChoices = [7, 30, 90]
    public static let limitChoices = [25, 50, 100]

    public init(id: UUID = UUID(), name: String, source: Source = .liked, artist: String = "",
                playedWithinDays: Int? = nil, notPlayedForDays: Int? = nil, minimumPlays: Int = 0,
                order: Order = .mostPlayed, limit: Int? = 50) {
        self.id = id
        self.name = name
        self.source = source
        self.artist = artist
        self.playedWithinDays = playedWithinDays
        self.notPlayedForDays = notPlayedForDays
        self.minimumPlays = minimumPlays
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
        playedWithinDays = try container.decodeIfPresent(Int.self, forKey: .playedWithinDays)
        notPlayedForDays = try container.decodeIfPresent(Int.self, forKey: .notPlayedForDays)
        minimumPlays = try container.decodeIfPresent(Int.self, forKey: .minimumPlays) ?? 0
        order = (try? container.decodeIfPresent(Order.self, forKey: .order)) ?? .mostPlayed
        limit = try container.decodeIfPresent(Int.self, forKey: .limit)
    }

    /// The rules in a line: "Liked songs · by Amy · not played in 30 days · most played · up to 50".
    public var summary: String {
        var parts = [source.rawValue]
        let artist = artist.trimmingCharacters(in: .whitespaces)
        if !artist.isEmpty { parts.append("by \(artist)") }
        if let days = playedWithinDays { parts.append("played in \(days) days") }
        if let days = notPlayedForDays { parts.append("not played in \(days) days") }
        if minimumPlays > 0 { parts.append("\(minimumPlays)+ plays") }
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
    /// The songs a smart playlist's rules pick now, playable ones only.
    public func songs(of smart: SmartPlaylist, now: Date) -> [MediaItem] {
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
        var seen = Set<String>()
        let wanted = Self.normalized(smart.artist)
        let picked = playable(candidates).filter { item in
            guard let id = item.videoId, seen.insert(id).inserted else { return false }
            if !wanted.isEmpty, !Self.isBy(item, artist: wanted, id: nil) { return false }
            let entry = plays[id]
            if let days = smart.playedWithinDays {
                guard let last = entry?.last, last >= now.addingTimeInterval(-Double(days) * 86_400) else { return false }
            }
            if let days = smart.notPlayedForDays, let last = entry?.last,
               last >= now.addingTimeInterval(-Double(days) * 86_400) { return false }
            return (entry?.count ?? 0) >= smart.minimumPlays
        }
        let ordered: [MediaItem]
        switch smart.order {
        case .newest:
            ordered = picked
        case .title:
            ordered = picked.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .mostPlayed, .recentlyPlayed, .leastRecentlyPlayed:
            // Stable: ties keep the source's order.
            let indexed = picked.enumerated().map { (offset: $0.offset, item: $0.element, entry: plays[$0.element.videoId ?? ""]) }
            ordered = indexed.sorted { a, b in
                let first: Bool?
                switch smart.order {
                case .mostPlayed:
                    let (x, y) = (a.entry?.count ?? 0, b.entry?.count ?? 0)
                    first = x == y ? nil : x > y
                case .recentlyPlayed:
                    let (x, y) = (a.entry?.last ?? .distantPast, b.entry?.last ?? .distantPast)
                    first = x == y ? nil : x > y
                default:
                    let (x, y) = (a.entry?.last ?? .distantPast, b.entry?.last ?? .distantPast)
                    first = x == y ? nil : x < y
                }
                return first ?? (a.offset < b.offset)
            }.map(\.item)
        }
        return smart.limit.map { Array(ordered.prefix($0)) } ?? ordered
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
