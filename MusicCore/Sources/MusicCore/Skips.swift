import Foundation

/// Songs you skip (Spotify Wrapped 2026 reads skips too): a song left for another before it
/// counted as a play. Stats shows the skip rate and the songs skipped most, whose menus can
/// snooze, hide or stop suggesting them.
extension LocalLibrary {
    public static let skipDays = 90
    public static let skipLimit = 2_000
    /// Skipped this often in the period to be listed.
    public static let skippedOften = 3

    public mutating func recordSkip(_ item: MediaItem, at date: Date) {
        guard item.videoId != nil else { return }
        skips.insert(Play(item: item, at: date), at: 0)
        let cutoff = date.addingTimeInterval(-Double(Self.skipDays) * 86_400)
        skips.removeAll { $0.at < cutoff }
        if skips.count > Self.skipLimit { skips.removeLast(skips.count - Self.skipLimit) }
    }

    /// Undo of a skip: takes back this song's newest skip if it was recorded at or after `since`.
    public mutating func forgetSkip(of videoId: String, since: Date) {
        guard let index = skips.firstIndex(where: { $0.item.videoId == videoId }), skips[index].at >= since else { return }
        skips.remove(at: index)
    }

    /// Songs skipped at least three times in the last `days`, most first (ties: most recent),
    /// leaving out songs that no longer play (hidden, snoozed or by a hidden artist).
    public func mostSkipped(days: Int, now: Date) -> [SongPlays] {
        var counts: [String: (song: SongPlays, last: Date)] = [:]
        for skip in Self.within(days, of: now, skips) {
            guard let id = skip.item.videoId, !isBlocked(skip.item) else { continue }
            if let entry = counts[id] {
                counts[id] = (SongPlays(item: entry.song.item, plays: entry.song.plays + 1), max(entry.last, skip.at))
            } else {
                counts[id] = (SongPlays(item: skip.item, plays: 1), skip.at)
            }
        }
        return counts.values.filter { $0.song.plays >= Self.skippedOften }
            .sorted { $0.song.plays != $1.song.plays ? $0.song.plays > $1.song.plays : $0.last > $1.last }
            .map(\.song)
    }

    /// The share of songs skipped in the last `days`, in percent: skips against skips and plays,
    /// nil under 20 of them together.
    public func skipRate(days: Int, now: Date) -> Int? {
        let skipped = Self.within(days, of: now, skips).count
        let played = Self.within(days, of: now, history).count
        guard skipped + played >= 20 else { return nil }
        return Int((Double(skipped) * 100 / Double(skipped + played)).rounded())
    }

    /// The plays or skips in the last `days` up to `now`.
    private static func within(_ days: Int, of now: Date, _ list: [Play]) -> [Play] {
        let cutoff = now.addingTimeInterval(-Double(days) * 86_400)
        return list.filter { $0.at >= cutoff && $0.at <= now }
    }
}
