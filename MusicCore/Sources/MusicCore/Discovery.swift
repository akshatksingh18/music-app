import Foundation

/// New albums and singles from the artists Akshat follows, read from their artist pages.
public enum Releases {
    /// The release year in an album card's subtitle ("2024", "Single • 2025"), if any.
    public static func year(of item: MediaItem) -> Int? {
        for part in item.subtitle.components(separatedBy: " • ").reversed() {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            if trimmed.count == 4, let year = Int(trimmed), (1900...2200).contains(year) { return year }
        }
        return nil
    }

    /// Albums and singles from `since` on, newest year first (page and shelf order within a
    /// year), each once.
    public static func recent(from pages: [ArtistPage], since: Int, limit: Int = 40) -> [MediaItem] {
        var found: [(year: Int, order: Int, item: MediaItem)] = []
        var seen = Set<String>()
        var order = 0
        for page in pages {
            for shelf in page.shelves {
                for item in shelf.items where item.kind == .album {
                    guard let year = year(of: item), year >= since else { continue }
                    let key = item.browseId ?? "\(item.artist.lowercased())|\(item.title.lowercased())"
                    let titleKey = "\(page.name.lowercased())|\(item.title.lowercased())"
                    guard seen.insert(key).inserted, seen.insert(titleKey).inserted else { continue }
                    var release = item
                    if release.artist.isEmpty { release.artist = page.name }
                    // An artist's page leaves their name out; among several artists the row needs it.
                    if !release.subtitle.contains(release.artist) { release.subtitle = "\(release.artist) • \(release.subtitle)" }
                    found.append((year, order, release))
                    order += 1
                }
            }
        }
        return found
            .sorted { $0.year != $1.year ? $0.year > $1.year : $0.order < $1.order }
            .prefix(limit)
            .map(\.item)
    }

    /// The releases that were not in What's new when it was last open; none before its first time.
    public static func unseen(_ releases: [MediaItem], seen: [String]) -> [MediaItem] {
        seen.isEmpty ? [] : releases.filter { !seen.contains($0.browseId ?? $0.title) }
    }

    /// What's new was opened: its releases join the ones seen, the latest 300 kept.
    public static func seen(_ releases: [MediaItem], before: [String]) -> [String] {
        let shown = releases.map { $0.browseId ?? $0.title }
        return Array((shown + before.filter { !shown.contains($0) }).prefix(300))
    }
}

/// Songs to add to a phone playlist, from YouTube Music's radios for a few of its songs.
public enum PlaylistSuggestions {
    /// Up to `count` songs to start radios from: the newest additions first, then spread over
    /// the rest, so the suggestions follow where the playlist is going.
    public static func seeds(_ items: [MediaItem], count: Int = 3) -> [MediaItem] {
        let songs = items.filter { $0.videoId != nil }
        guard songs.count > count else { return songs.reversed() }
        var picks: [Int] = []
        let last = songs.count - 1
        for step in 0..<count {
            let index = last - step * last / max(count - 1, 1)
            if !picks.contains(index) { picks.append(index) }
        }
        return picks.map { songs[$0] }
    }

    /// Takes the radios in turn (first song of each, then the second…), leaving out songs in
    /// `excluding` (the playlist, hidden songs) and repeats.
    public static func pick(from radios: [[MediaItem]], excluding: Set<String>, limit: Int = 10) -> [MediaItem] {
        var seen = excluding
        var result: [MediaItem] = []
        let longest = radios.map(\.count).max() ?? 0
        for position in 0..<longest {
            for radio in radios where position < radio.count {
                let item = radio[position]
                guard let id = item.videoId, seen.insert(id).inserted else { continue }
                result.append(item)
                if result.count == limit { return result }
            }
        }
        return result
    }
}
