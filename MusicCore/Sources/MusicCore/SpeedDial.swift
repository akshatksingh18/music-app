import Foundation

extension Mixes {
    /// Home's Speed dial (YouTube Music's): the songs gone back to lately, for one tap. Over 30
    /// days, each play counts half as much per week ago, so this week's favourites lead where On
    /// repeat ranks by plays alone; played twice or more, most recently played first on a tie. The
    /// songs kept there (`dialSongs`) come first.
    public static func speedDial(kept: [MediaItem] = [], history: [Play], now: Date, limit: Int = 9) -> [MediaItem] {
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        var scores: [String: (score: Double, plays: Int, last: Date, item: MediaItem)] = [:]
        for play in history where play.at >= cutoff && play.at <= now {
            guard let id = play.item.videoId else { continue }
            let weight = pow(0.5, now.timeIntervalSince(play.at) / (7 * 86_400))
            if var found = scores[id] {
                found.score += weight
                found.plays += 1
                if play.at > found.last { found.last = play.at; found.item = play.item }
                scores[id] = found
            } else {
                scores[id] = (weight, 1, play.at, play.item)
            }
        }
        let stays = Set(kept.compactMap(\.videoId))
        let played = scores.values
            .filter { $0.plays >= 2 && !($0.item.videoId.map(stays.contains) ?? true) }
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.last > $1.last }
            .map { $0.item }
        return Array((kept + played).prefix(limit))
    }
}
