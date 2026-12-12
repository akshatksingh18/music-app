import Foundation

/// The plays kept on the phone as a CSV file (Settings → Your library → Export listening
/// history), oldest first: time (ISO 8601, UTC), title, artist, album, seconds, video ID.
public enum HistoryExport {
    public static let header = "played_at,title,artist,album,seconds,video_id"

    public static func csv(_ history: [Play]) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: "UTC")
        let rows = history.reversed().map { play in
            [formatter.string(from: play.at), play.item.title, LocalLibrary.mainArtist(of: play.item), play.item.album,
             play.item.duration.map { String(Int($0.rounded())) } ?? "", play.item.videoId ?? ""]
                .map(field).joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }

    /// A CSV field: quoted when it holds a comma, quote or line break (quotes doubled).
    static func field(_ text: String) -> String {
        guard text.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
