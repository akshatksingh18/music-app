import Foundation

/// One question of the listening quiz: pick the right choice, then see the fact behind it.
public struct QuizQuestion: Hashable, Sendable, Identifiable {
    public var id: Int
    public var prompt: String
    public var choices: [String]
    /// The right choice's index in `choices`.
    public var answer: Int
    public var fact: String
}

/// A quiz about your own listening over a period (Spotify's Music Quiz, but from the plays kept
/// on the phone): top song, top artist, which of two songs you played more, top album and
/// minutes. A question is asked only when its answer is clear (no tie for first).
public enum ListeningQuiz {
    /// Fewer questions than this make no quiz.
    public static let minimumQuestions = 3

    public static func questions(stats: ListeningStats, period: String) -> [QuizQuestion] {
        var generator = SystemRandomNumberGenerator()
        return questions(stats: stats, period: period, using: &generator)
    }

    public static func questions<G: RandomNumberGenerator>(
        stats: ListeningStats, period: String, using generator: inout G
    ) -> [QuizQuestion] {
        var found: [QuizQuestion] = []
        let songs = stats.topSongs.map { (label: label($0.item.title, $0.item.artist), plays: $0.plays) }
        if let top = topPick(songs) {
            add(&found, "Which song did you play most in the last \(period)?", top, songs, using: &generator)
        }
        let artists = stats.topArtists.map { (label: $0.name, plays: $0.plays) }
        if let top = topPick(artists) {
            add(&found, "Who was your top artist in the last \(period)?", top, artists, using: &generator)
        }
        if let pair = headToHead(songs, using: &generator) {
            let choices = [pair.more.label, pair.less.label].shuffled(using: &generator)
            found.append(QuizQuestion(
                id: found.count, prompt: "Which did you play more?", choices: choices,
                answer: choices.firstIndex(of: pair.more.label) ?? 0,
                fact: "\(pair.more.label): \(plays(pair.more.plays)); \(pair.less.label): \(plays(pair.less.plays))."
            ))
        }
        let albums = stats.topAlbums.map { (label: label($0.title, $0.artist), plays: $0.plays) }
        if let top = topPick(albums) {
            add(&found, "Which album did you play most in the last \(period)?", top, albums, using: &generator)
        }
        if let minutes = minutesQuestion(stats, period: period, id: found.count, using: &generator) {
            found.append(minutes)
        }
        return found
    }

    private typealias Entry = (label: String, plays: Int)

    private static func label(_ title: String, _ artist: String) -> String {
        artist.isEmpty ? title : "\(title) · \(artist)"
    }

    private static func plays(_ count: Int) -> String {
        count == 1 ? "1 play" : "\(count) plays"
    }

    /// The first entry when it beats the second and three other names can go beside it.
    private static func topPick(_ entries: [Entry]) -> Entry? {
        guard entries.count >= 4, entries[0].plays > entries[1].plays else { return nil }
        return Set(entries.prefix(4).map(\.label)).count == 4 ? entries[0] : nil
    }

    private static func add<G: RandomNumberGenerator>(
        _ found: inout [QuizQuestion], _ prompt: String, _ top: Entry, _ entries: [Entry], using generator: inout G
    ) {
        let others = entries.dropFirst().prefix(3).map(\.label)
        let choices = ([top.label] + others).shuffled(using: &generator)
        found.append(QuizQuestion(
            id: found.count, prompt: prompt, choices: choices, answer: choices.firstIndex(of: top.label) ?? 0,
            fact: "\(top.label): \(plays(top.plays))."
        ))
    }

    /// Two of the top songs (not the very top, asked already) with different plays.
    private static func headToHead<G: RandomNumberGenerator>(
        _ songs: [Entry], using generator: inout G
    ) -> (more: Entry, less: Entry)? {
        let pool = Array(songs.dropFirst().prefix(12))
        var pairs: [(Entry, Entry)] = []
        for (index, first) in pool.enumerated() {
            for second in pool.dropFirst(index + 1) where first.plays > second.plays && first.label != second.label {
                pairs.append((first, second))
            }
        }
        guard !pairs.isEmpty else { return nil }
        let pick = pairs[Int.random(in: 0..<pairs.count, using: &generator)]
        return (more: pick.0, less: pick.1)
    }

    /// About how many minutes: the right number to the nearest ten beside half, one and a half
    /// and twice it.
    private static func minutesQuestion<G: RandomNumberGenerator>(
        _ stats: ListeningStats, period: String, id: Int, using generator: inout G
    ) -> QuizQuestion? {
        guard stats.minutes >= 30 else { return nil }
        func tens(_ value: Double) -> Int { Swift.max(10, Int((value / 10).rounded()) * 10) }
        let right = tens(Double(stats.minutes))
        let wrong = [0.5, 1.5, 2].map { tens(Double(right) * $0) }.filter { $0 != right }
        let numbers = Array(Set([right] + wrong))
        guard numbers.count == 4 else { return nil }
        let choices = numbers.shuffled(using: &generator).map { "\($0) minutes" }
        return QuizQuestion(
            id: id, prompt: "About how many minutes did you listen in the last \(period)?", choices: choices,
            answer: choices.firstIndex(of: "\(right) minutes") ?? 0,
            fact: "\(stats.minutes) minutes over \(plays(stats.plays))."
        )
    }
}
