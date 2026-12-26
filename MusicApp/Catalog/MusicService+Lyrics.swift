import Foundation
import MusicCore

/// The lyrics picked by hand for a song (⋯ → Other lyrics), kept in a file by song.
@MainActor
enum LyricsChoices {
    private static let url = URL.applicationSupportDirectory.appending(path: "lyrics-choices.json")

    private(set) static var all: [String: MusicService.SongLyrics] = {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: MusicService.SongLyrics].self, from: data)) ?? [:]
    }()

    static func set(_ lyrics: MusicService.SongLyrics?, for videoId: String) {
        all[videoId] = lyrics
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(all).write(to: url, options: .atomic)
    }
}

extension MusicService {
    /// Keeps this version for the song; nil goes back to the usual one. The timing starts over.
    func pickLyrics(_ record: LRCLIBRecord?, for videoId: String) {
        let lyrics = record.map { record in
            SongLyrics(synced: record.syncedLyrics.flatMap { SyncedLyrics(lrc: $0) }, plain: record.plainLyrics,
                       source: "Source: LRCLIB, picked by you")
        }
        LyricsChoices.set(lyrics, for: videoId)
        songLyricsCache[videoId] = nil
        LyricsTiming.set(0, for: videoId)
        lyricsPicked += 1
    }
}
