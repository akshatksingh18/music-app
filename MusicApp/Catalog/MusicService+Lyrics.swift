import Foundation
import MusicCore

/// The lyrics picked by hand for a song (⋯ → Other lyrics), and the songs whose lyrics are hidden,
/// kept in a file by song.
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

    static func isHidden(_ videoId: String?) -> Bool { videoId.flatMap { all[$0]?.hidden } ?? false }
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

    /// Shows no lyrics for a song that only gets wrong ones, or shows them again, those picked by
    /// hand included.
    func hideLyrics(_ hide: Bool, for videoId: String) {
        var kept = LyricsChoices.all[videoId] ?? SongLyrics(source: "")
        kept.hidden = hide ? true : nil
        LyricsChoices.set(hide || kept.synced != nil || kept.plain != nil ? kept : nil, for: videoId)
        lyricsPicked += 1
    }

    /// The lyrics on the phone, for Search Library: those kept with downloads and those picked by
    /// hand, for songs in the library. Read away from the main thread.
    func lyricsOnPhone() async -> [LyricsSearch.Song] {
        var seen = Set<String>()
        let known = library.library
        let songs = known.playable(known.liked + known.playlists.flatMap(\.items) + player.downloads.items + known.history.map(\.item))
        let sources: [(item: MediaItem, picked: SongLyrics?, file: URL)] = songs.compactMap { item in
            guard let id = item.videoId, seen.insert(id).inserted, !LyricsChoices.isHidden(id) else { return nil }
            let picked = LyricsChoices.all[id]
            guard picked != nil || player.downloads.contains(id) else { return nil }
            return (item, picked, player.downloads.lyricsURL(of: id))
        }
        return await Task.detached(priority: .userInitiated) {
            sources.compactMap { source in
                let kept = source.picked ?? (try? Data(contentsOf: source.file)).flatMap { try? JSONDecoder().decode(SongLyrics.self, from: $0) }
                return kept.map { LyricsSearch.Song(item: source.item, lines: $0.indexedLines.map(\.text)) }
            }
        }.value
    }
}
