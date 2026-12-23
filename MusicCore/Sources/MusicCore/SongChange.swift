import Foundation

/// Whether the page's report describes one song. When a song changes, YouTube Music's address
/// (the song's ID) and its names change at different moments, so for a few seconds one song's ID
/// comes with another's title: lyrics looked up then are the wrong song's.
public struct SongChange: Equatable, Sendable {
    /// Two songs in a row can share their names (a song and its video): after this long the
    /// report is believed.
    public static let patience: TimeInterval = 4

    private var videoId: String?
    private var names: String?
    private var since: Date?

    public init() {}

    /// Takes in a report; true when its ID and names belong together. `names` is empty while the
    /// page names no song.
    public mutating func isSettled(videoId: String?, names: String, now: Date) -> Bool {
        guard let videoId else { return !names.isEmpty }
        guard !names.isEmpty else {
            if videoId != self.videoId, since == nil { since = now }
            return false
        }
        let sameId = videoId == self.videoId
        let sameNames = names == self.names
        if sameId != sameNames, self.videoId != nil {
            let start = since ?? now
            since = start
            guard now.timeIntervalSince(start) >= Self.patience else { return false }
        }
        self.videoId = videoId
        self.names = names
        since = nil
        return true
    }
}
