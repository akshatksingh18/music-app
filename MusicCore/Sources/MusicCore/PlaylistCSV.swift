import Foundation

/// Song lists as CSV: a phone playlist or Liked songs exported (More → Export as CSV), and CSV
/// playlists read for import (Exportify's Spotify playlists, other apps' exports, this app's own).
public enum PlaylistCSV {
    public static let header = "title,artist,album,seconds,video_id"

    public static func csv(_ items: [MediaItem]) -> String {
        let rows = items.map { item in
            [item.title, LocalLibrary.mainArtist(of: item), item.album,
             item.duration.map { String(Int($0.rounded())) } ?? "", item.videoId ?? ""]
                .map(HistoryExport.field).joined(separator: ",")
        }
        return ([header] + rows).joined(separator: "\n") + "\n"
    }

    /// The songs in a CSV file with a header row naming a title column ("Track Name", "Title",
    /// "Song"…) and, if present, artist, album and `video_id` columns; none without a title column.
    public static func tracks(_ text: String) -> [SpotifyTrack] {
        var rows = self.rows(text)
        guard !rows.isEmpty else { return [] }
        let names = rows.removeFirst().map { $0.trimmingCharacters(in: .whitespaces).lowercased() }
        func column(_ wanted: [String]) -> Int? {
            wanted.lazy.compactMap { names.firstIndex(of: $0) }.first
        }
        guard let title = column(["track name", "title", "song", "song name", "track", "name"]) else { return [] }
        let artist = column(["artist name(s)", "artist", "artists", "artist name", "artist(s)", "artist names"])
        let album = column(["album name", "album", "album title"])
        let video = column(["video_id"])
        return rows.compactMap { row in
            func value(_ index: Int?) -> String? { index.flatMap { row.indices.contains($0) ? row[$0] : nil } }
            var track = SpotifyExport.track(title: value(title), artist: value(artist), album: value(album))
            if let id = value(video)?.trimmingCharacters(in: .whitespaces), !id.isEmpty { track?.videoId = id }
            return track
        }
    }

    /// The fields of each non-empty line: quoted fields may hold commas, line breaks and doubled
    /// quotes; a leading byte-order mark and CRLF line ends are allowed.
    static func rows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var characters = Array(text.hasPrefix("\u{FEFF}") ? String(text.dropFirst()) : text)
        characters.append("\n")
        var index = 0
        while index < characters.count {
            let character = characters[index]
            if quoted {
                if character == "\"" {
                    if index + 1 < characters.count, characters[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        quoted = false
                    }
                } else {
                    field.append(character)
                }
            } else if character == "\"" && field.isEmpty {
                quoted = true
            } else if character == "," {
                row.append(field)
                field = ""
            } else if character == "\n" || character == "\r" || character == "\r\n" {
                row.append(field)
                field = ""
                if !(row.count == 1 && row[0].isEmpty) { rows.append(row) }
                row = []
            } else {
                field.append(character)
            }
            index += 1
        }
        return rows
    }
}
