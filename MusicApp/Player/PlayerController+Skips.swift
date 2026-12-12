import CryptoKit
import Foundation
import MusicCore
import WebKit

/// Skipping the non-music parts of music videos: each song's parts are asked of SponsorBlock by
/// a four-character hash prefix (`SponsorBlock`), kept for the session, and handed to the page
/// (`skips.js`), which seeks past them. Saved songs from Downloads are left as they are.
extension PlayerController {
    /// No cookies, no cache on disk, a short wait: a missing answer only means nothing skips.
    private static let skipSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 8
        return URLSession(configuration: configuration)
    }()

    static let skipCacheLimit = 300

    /// A new song started on the page: look up its parts to skip.
    func loadSkips(for videoId: String) {
        skipTask?.cancel()
        guard settings.skipNonMusic else {
            sendSkips(videoId: nil, [])
            return
        }
        if let known = skipCache[videoId] {
            sendSkips(videoId: videoId, known)
            return
        }
        sendSkips(videoId: nil, [])
        skipTask = Task { [weak self] in
            guard let segments = await Self.fetchSkips(videoId), !Task.isCancelled, let self else { return }
            if skipCache.count >= Self.skipCacheLimit { skipCache.removeAll() }
            skipCache[videoId] = segments
            guard lastRecordedVideoId == videoId else { return }
            sendSkips(videoId: videoId, segments)
            if !segments.isEmpty { record("SponsorBlock: \(segments.count) non-music part(s) to skip") }
        }
    }

    /// The switch changed: apply it to the song playing.
    func skipSettingChanged() {
        if let videoId = lastRecordedVideoId {
            loadSkips(for: videoId)
        } else {
            sendSkips(videoId: nil, [])
        }
    }

    /// nil when the lookup failed (tried again next time the song plays); [] when none are marked.
    private static func fetchSkips(_ videoId: String) async -> [SkipSegment]? {
        let digest = SHA256.hash(data: Data(videoId.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let url = SponsorBlock.url(hashPrefix: String(digest.prefix(SponsorBlock.prefixLength))) else { return nil }
        guard let answer = try? await skipSession.data(from: url),
              let status = (answer.1 as? HTTPURLResponse)?.statusCode else { return nil }
        if status == 404 { return [] }
        guard status == 200 else { return nil }
        return SponsorBlock.segments(in: answer.0, videoId: videoId)
    }

    private func sendSkips(videoId: String?, _ segments: [SkipSegment]) {
        let parts: [[String: Double]] = segments.map { ["start": $0.start, "end": $0.end] }
        let id: Any = videoId ?? NSNull()
        Task {
            _ = try? await webView.callAsyncJavaScript(
                "if (window.__musicApp && window.__musicApp.setSkips) window.__musicApp.setSkips(videoId, parts)",
                arguments: ["videoId": id, "parts": parts], in: nil, contentWorld: .page)
        }
    }
}
