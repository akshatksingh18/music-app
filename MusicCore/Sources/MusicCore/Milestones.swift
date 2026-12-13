import Foundation

/// Listening milestones (Apple Music Replay's): total minutes, an artist's plays or a song's
/// plays passing a round number, with the month it happened, worked out from the months kept
/// (`LocalLibrary.listeningMonths`). Each month keeps only its top songs and artists, so a count
/// is what those tops recorded. Stats → Milestones shows the newest.
public struct Milestone: Equatable, Sendable, Identifiable {
    public enum Subject: Equatable, Sendable {
        case minutes
        case artist(String)
        case song(MediaItem)
    }

    public let subject: Subject
    public let count: Int
    /// The month it was passed ("2026-03").
    public let month: String

    public var id: String {
        switch subject {
        case .minutes: "minutes-\(count)"
        case .artist(let name): "artist-\(LocalLibrary.normalized(name))-\(count)"
        case .song(let item): "song-\(item.videoId ?? item.id)-\(count)"
        }
    }

    /// "10,000 minutes", "100 plays of Alpha", "50 plays of Song".
    public var title: String {
        switch subject {
        case .minutes: "\(Self.grouped(count)) minutes"
        case .artist(let name): "\(Self.grouped(count)) plays of \(name)"
        case .song(let item): "\(Self.grouped(count)) plays of \(item.title)"
        }
    }

    /// 10000 as "10,000", the same on every phone and in tests.
    static func grouped(_ number: Int) -> String {
        let digits = Array(String(number))
        return digits.enumerated().map { index, digit in
            index > 0 && (digits.count - index) % 3 == 0 ? ",\(digit)" : String(digit)
        }.joined()
    }

    public static let minuteSteps = [1_000, 5_000, 10_000, 25_000, 50_000, 100_000, 250_000]
    public static let artistSteps = [50, 100, 250, 500, 1_000, 2_500]
    public static let songSteps = [25, 50, 100, 250, 500]

    /// Every milestone passed, newest month first; in a month, minutes, then artists, then songs,
    /// bigger counts first.
    public static func all(in months: [MonthSummary]) -> [Milestone] {
        var minutes = 0.0
        var artists: [String: (name: String, plays: Int)] = [:]
        var songs: [String: (item: MediaItem, plays: Int)] = [:]
        var found: [[Milestone]] = []
        for month in months.filter({ $0.plays > 0 }).sorted(by: { $0.month < $1.month }) {
            var passed: [Milestone] = []
            let before = Int(minutes / 60)
            minutes += month.seconds
            for step in minuteSteps.reversed() where before < step && Int(minutes / 60) >= step {
                passed.append(Milestone(subject: .minutes, count: step, month: month.month))
            }
            var artistPassed: [Milestone] = []
            for artist in month.artists {
                let key = LocalLibrary.normalized(artist.name)
                let old = artists[key]?.plays ?? 0
                // The name as first played, so one artist keeps one spelling.
                let name = artists[key]?.name ?? artist.name
                artists[key] = (name, old + artist.plays)
                for step in artistSteps.reversed() where old < step && old + artist.plays >= step {
                    artistPassed.append(Milestone(subject: .artist(name), count: step, month: month.month))
                }
            }
            var songPassed: [Milestone] = []
            for song in month.songs {
                let key = song.item.videoId ?? song.item.id
                let old = songs[key]?.plays ?? 0
                songs[key] = (song.item, old + song.plays)
                for step in songSteps.reversed() where old < step && old + song.plays >= step {
                    songPassed.append(Milestone(subject: .song(song.item), count: step, month: month.month))
                }
            }
            passed += artistPassed.sorted(by: Self.biggerFirst)
            passed += songPassed.sorted(by: Self.biggerFirst)
            found.append(passed)
        }
        return found.reversed().flatMap { $0 }
    }

    private static func biggerFirst(_ a: Milestone, _ b: Milestone) -> Bool {
        a.count != b.count ? a.count > b.count : a.title < b.title
    }
}
