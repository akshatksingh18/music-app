import Foundation
import MusicCore

/// What the download page reports of each song: its whole file coming (the page may be on the next
/// song by then), and finished files, kept or not.
extension Downloader {
    // MARK: Whole files

    /// A song's whole-file fetch: started, how far, or not used.
    func wholeFile(_ message: [String: Any]) {
        guard let kind = message["kind"] as? String, kind.hasPrefix("wholeFile"), let videoId = message["videoId"] as? String else { return }
        if fetches[videoId] != nil {
            if kind == "wholeFileFailed" {
                loseFetches([videoId], because: "its whole file did not come")
            } else if let fraction = (message["fraction"] as? NSNumber)?.doubleValue {
                fetches[videoId]?.progress = min(1, max(0, fraction))
            }
            fetches[videoId]?.movedAt = Date()
            return
        }
        guard current?.videoId == videoId else { return }
        switch kind {
        case "wholeFileStart":
            wholeFileNoted = true
            fetchingWholeFile = true
            progress = 0
            lastProgressAt = Date()
            mayLeave = message["free"] as? Bool == true
            if mayLeave { moveOn() }
        case "wholeFileProgress":
            if let fraction = (message["fraction"] as? NSNumber)?.doubleValue { progress = min(1, max(progress, fraction)) }
            lastProgressAt = Date()
        case "wholeFileFailed":
            wholeFileNoted = true
            fetchingWholeFile = false
            mayLeave = false
        default:
            break
        }
    }

    /// Whole files that will not come after the page left their songs: the songs go back to the
    /// front, without counting a try, and the page stays with them next time.
    func loseFetches(_ videoIds: Set<String>, because reason: String) {
        for videoId in videoIds {
            fetches[videoId] = nil
            capture.drop(videoId)
        }
        let back = state.returnFinishing(videoIds)
        guard !back.isEmpty else { return }
        stayFor.formUnion(videoIds)
        save()
        log?("Downloads: \(Self.names(back)) back in the queue (\(reason))")
        startNext()
    }

    static func names(_ items: [MediaItem]) -> String {
        items.count == 1 ? items[0].title : "\(items.count) songs"
    }

    // MARK: Results

    /// A whole song: kept as a download with the queued item's names; the page, which may still
    /// name the song before, only fills what the item lacks.
    func keep(_ take: OfflineTake, file: URL, duration: Double) {
        var take = take
        if let item = state.downloading.first(where: { $0.videoId == take.videoId }) {
            if !item.title.isEmpty { take.title = item.title }
            if !item.artist.isEmpty { take.artist = item.artist }
            if !item.album.isEmpty { take.album = item.album }
            if let artwork = item.artwork(size: 544) { take.artworkURL = artwork }
        }
        downloads.save(take: take, file: file, duration: duration, requested: true)
        guard downloads.contains(take.videoId) else { return }
        onDownloaded?(MediaItem(kind: .song, title: take.title, subtitle: take.artist, artist: take.artist,
                                album: take.album ?? "", thumbnail: take.artworkURL, videoId: take.videoId, duration: duration))
    }

    func checked(_ take: OfflineTake, kept: Bool) {
        if let fetch = fetches[take.videoId] {
            guard kept || take.isWholeFile else { return }
            guard kept else {
                loseFetches([take.videoId], because: "its whole file did not check out")
                return
            }
            log?("Downloads: \(take.title.isEmpty ? take.videoId : take.title) fetched as a whole file in \(Int(Date().timeIntervalSince(fetch.startedAt))) s")
            fetches[take.videoId] = nil
            stayFor.remove(take.videoId)
            state.finish(take.videoId)
            save()
            moveOn()
            return
        }
        guard let current, take.videoId == current.videoId else { return }
        if kept {
            if take.isWholeFile {
                log?("Downloads: \(current.title) fetched as a whole file in \(Int(Date().timeIntervalSince(startedAt))) s")
            } else if !wholeFileNoted, wholeFileAllowed() {
                log?("Downloads: the page's audio address was not seen, so \(current.title) played through")
            }
            // Whole and kept: done, even when the take began before a pause and resume.
            state.finish(take.videoId)
            stayFor.remove(take.videoId)
            save()
            progress = 0
            startNext()
        } else if take.isWholeFile {
            // The song keeps playing through; that copy is the fallback, so no try is lost.
            fetchingWholeFile = false
            mayLeave = false
            log?("Downloads: the whole file of \(current.title) did not check out (\(take.playable == true ? "its length does not match the song" : "iOS cannot play it")); it plays through instead")
        } else if take.startedAt >= startedAt.addingTimeInterval(-1) {
            retryCurrent(because: take.verdict)
        }
        // A broken take from before this try (cut off by a pause) is not this try's result.
    }
}
