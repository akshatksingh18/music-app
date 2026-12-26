import Foundation
import MusicCore

/// Asks LRCLIB (lrclib.net, a free lyrics database) for a song's lyrics. Approved by Akshat as
/// the one network request outside YouTube Music: it sends only the song's title, artist,
/// album and length, with no cookies or account, and can be turned off in Settings.
enum LRCLIBClient {
    /// The Settings switch (on unless turned off).
    static let settingKey = "syncedLyrics"
    static var isEnabled: Bool { UserDefaults.standard.object(forKey: settingKey) as? Bool ?? true }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
        configuration.httpAdditionalHeaders = ["User-Agent": "MusicApp/\(version) (personal use)"]
        return URLSession(configuration: configuration)
    }()

    /// The best LRCLIB entry for the song: an exact match first, then a search.
    static func record(for item: MediaItem) async throws -> LRCLIBRecord? {
        var plainMatch: LRCLIBRecord?
        if let url = LRCLIB.getURL(title: item.title, artist: item.artist, album: item.album, duration: item.duration),
           let record: LRCLIBRecord = try await load(url) {
            if record.hasSynced || record.instrumental == true { return record }
            if record.hasPlain { plainMatch = record }
        }
        if let url = LRCLIB.searchURL(title: item.title, artist: item.artist),
           let records: [LRCLIBRecord] = try await load(url),
           let best = LRCLIB.best(records, duration: item.duration), best.hasSynced || plainMatch == nil {
            return best
        }
        return plainMatch
    }

    /// Every version LRCLIB has under the song's title and artist, to pick from.
    static func versions(for item: MediaItem) async throws -> [LRCLIBRecord] {
        guard let url = LRCLIB.searchURL(title: item.title, artist: item.artist) else { return [] }
        let records: [LRCLIBRecord]? = try await load(url)
        return LRCLIB.choices(records ?? [], duration: item.duration)
    }

    /// Decodes a 200 answer; nil for 404 (not in the database).
    private static func load<Value: Decodable>(_ url: URL) async throws -> Value? {
        let (data, response) = try await session.data(from: url)
        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }
}
