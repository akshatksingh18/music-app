import AVFoundation
import Foundation
import MusicCore
import Observation

/// The offline test: joins the audio pieces `offline.js` copies from the page into one file per
/// song on the phone, says whether iOS can play the file, and plays it without the page. The
/// pieces are the ones the page already received; on the download page `wholefile.js` also
/// sends whole files it fetched from the page's own audio address, joined the same way.
@MainActor
@Observable
final class OfflineTest {
    private(set) var takes: [OfflineTake]
    /// How the page plays songs, from the last probe ("buffer", "hls", "file").
    private(set) var pageSource: String?
    private(set) var playingId: String?

    @ObservationIgnored var log: ((String) -> Void)?
    /// Songs already in Downloads are not copied again.
    @ObservationIgnored var isSaved: ((String) -> Bool)?
    /// A whole song whose file iOS plays: its take, the file and its length (Downloads takes the file).
    @ObservationIgnored var onWholeSong: ((OfflineTake, URL, Double) -> Void)?
    /// Each finished take once its file was checked: whether it went to Downloads.
    @ObservationIgnored var onChecked: ((OfflineTake, Bool) -> Void)?
    @ObservationIgnored private var active: [String: OfflineTake] = [:]
    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var endObserver: NSObjectProtocol?

    private let key: String
    /// Where the pieces and files are kept (Application Support, not backed up).
    let folder: URL
    static let keep = 6

    /// `name` keeps each user's takes apart: the played-songs test and the downloader.
    init(storageKey: String = "offlineTakes", folderName: String = "OfflineTest") {
        key = storageKey
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        folder = base.appendingPathComponent(folderName, isDirectory: true)
        let stored = UserDefaults.standard.data(forKey: storageKey)
        let saved = stored.flatMap { try? JSONDecoder().decode(LossyList<OfflineTake>.self, from: $0).items }
        takes = saved ?? []
        // Nothing is being saved at launch: files no take owns are left over (a list that
        // was not read, missing or damaged, leaves its files be).
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in OfflineTake.strayFiles(names, takes: takes, listRead: stored != nil && saved != nil) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
        // WebM songs saved before the repackager existed: make their CAF copies now.
        let manager = FileManager.default
        for take in takes where take.container == .webm && take.finished
            && manager.fileExists(atPath: url(of: take).path) && !manager.fileExists(atPath: playURL(of: take).path) {
            check(take)
        }
    }

    func url(of take: OfflineTake) -> URL { folder.appendingPathComponent(take.fileName) }

    /// The file played: the joined pieces, or their CAF copy when the page sent WebM.
    func playURL(of take: OfflineTake) -> URL { folder.appendingPathComponent(take.playFileName) }

    var totalBytes: Int { takes.reduce(0) { $0 + $1.bytes } }

    // MARK: Messages from offline.js

    func handle(_ message: [String: Any], state: PlaybackState) {
        let kind = message["kind"] as? String ?? ""
        let videoId = message["videoId"] as? String
        switch kind {
        case "probe":
            let source = message["source"] as? String ?? "?"
            pageSource = source
            let mse = (message["mediaSource"] as? Bool) == true ? "yes" : "no"
            let managed = (message["managed"] as? Bool) == true ? "yes" : "no"
            log?("Offline test: page plays through \(source) (MediaSource \(mse), Managed \(managed))")
        case "buffer":
            log?("Offline test: page buffer \(message["mime"] as? String ?? "?")")
        case "chunk":
            guard let videoId, let take = (message["take"] as? NSNumber)?.intValue,
                  let text = message["data"] as? String, let data = Data(base64Encoded: text) else { return }
            chunk(videoId: videoId, take: take, mime: message["mime"] as? String ?? "",
                  index: (message["index"] as? NSNumber)?.intValue ?? 0,
                  box: message["box"] as? String ?? "", data: data, state: state)
        // Seeks and the end are the played copy's; a whole file being fetched is not touched.
        case "seeked":
            let position = (message["position"] as? NSNumber)?.doubleValue ?? 0
            update(videoId) { if !$0.isWholeFile { $0.noteSeek(at: position) } }
        case "ended":
            update(videoId) { if !$0.isWholeFile { $0.reachedEnd = true } }
            finish { $0.videoId == videoId && !$0.isWholeFile }
        case "wholeFileStart":
            log?("Whole file: fetching \(((message["bytes"] as? NSNumber)?.intValue ?? 0) / 1024) KB at once")
        case "wholeFileDone":
            // Every byte arrived in order: the take is the whole song, checked like a played one.
            guard let videoId, let take = (message["take"] as? NSNumber)?.intValue,
                  var done = active["\(videoId)#\(take)"] else { return }
            done.reachedEnd = true
            // The page may already be on the next song, so the length comes with the message.
            if let duration = (message["duration"] as? NSNumber)?.doubleValue { done.notePosition(0, duration: duration) }
            active["\(videoId)#\(take)"] = done
            finish { $0.videoId == videoId && $0.take == take }
        case "wholeFileFailed":
            log?("Whole file: not used (\(message["reason"] as? String ?? "unknown")); the song plays through instead")
            if let videoId, let take = (message["take"] as? NSNumber)?.intValue { discard("\(videoId)#\(take)") }
        default:
            break
        }
    }

    /// Each state message: positions for the song playing; played copies of other songs are
    /// finished (a whole file finishes by itself, whatever the page plays).
    func observe(_ state: PlaybackState) {
        guard !state.adShowing, let videoId = state.videoId else { return }
        update(videoId) { $0.notePosition(state.position, duration: state.duration) }
        finish { $0.videoId != videoId && !$0.isWholeFile }
    }

    private func chunk(videoId: String, take: Int, mime: String, index: Int, box: String, data: Data, state: PlaybackState) {
        let key = "\(videoId)#\(take)"
        var current: OfflineTake
        if let existing = active[key] {
            current = existing
        } else {
            guard isSaved?(videoId) != true else { return }
            current = OfflineTake(videoId: videoId, take: take, mime: mime, startedAt: Date())
            if state.videoId == videoId {
                current.title = state.title
                current.artist = state.artist
                current.album = state.album
                current.artworkURL = state.artworkURL
                // A whole file can arrive before the next state message: the length is known now.
                current.notePosition(0, duration: state.duration)
            }
            log?("Offline test: saving \(current.title.isEmpty ? videoId : current.title) (\(mime))")
        }
        do {
            try append(data, to: url(of: current))
            current.add(index: index, box: box, size: data.count)
        } catch {
            log?("Offline test: could not write (\(error.localizedDescription))")
        }
        active[key] = current
    }

    private func append(_ data: Data, to url: URL) throws {
        let manager = FileManager.default
        if !manager.fileExists(atPath: url.path) {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            var directory = folder
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? directory.setResourceValues(values)
            try data.write(to: url)
            return
        }
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: data)
    }

    /// A take that will not be finished (a whole-file fetch that failed): its file goes.
    private func discard(_ key: String) {
        guard let take = active.removeValue(forKey: key) else { return }
        try? FileManager.default.removeItem(at: url(of: take))
    }

    /// The page stopped for good (cancelled, paused or tried again): its unfinished takes go, so
    /// nothing of them mixes with the next try.
    func abandon() {
        for key in Array(active.keys) { discard(key) }
    }

    /// Drops a song's unfinished takes: all of them, or only the copy made as it played.
    func drop(_ videoId: String, playedOnly: Bool = false) {
        for (key, take) in active where take.videoId == videoId && !(playedOnly && take.isWholeFile) { discard(key) }
    }

    private func update(_ videoId: String?, _ change: (inout OfflineTake) -> Void) {
        guard let videoId else { return }
        for (key, var take) in active where take.videoId == videoId {
            change(&take)
            active[key] = take
        }
    }

    private func finish(where matches: (OfflineTake) -> Bool) {
        let done = active.filter { matches($0.value) }
        guard !done.isEmpty else { return }
        let superseded = OfflineTake.superseded(Array(done.values))
        for (key, var take) in done {
            guard !superseded.contains(take.id) else {
                discard(key)
                continue
            }
            active[key] = nil
            take.finished = true
            takes.insert(take, at: 0)
            log?("Offline test: \(take.title.isEmpty ? take.videoId : take.title): \(take.verdict), \(take.bytes / 1024) KB in \(take.chunks) pieces")
            check(take)
        }
        for old in OfflineTake.trim(&takes, limit: Self.keep) {
            try? FileManager.default.removeItem(at: url(of: old))
            try? FileManager.default.removeItem(at: playURL(of: old))
        }
        save()
    }

    /// Repackages WebM as CAF (iOS cannot play WebM), then asks AVFoundation whether the file
    /// plays, and how long it is.
    private func check(_ take: OfflineTake) {
        let source = url(of: take)
        let target = playURL(of: take)
        let webM = take.container == .webm
        Task {
            if webM {
                let note = await Task.detached(priority: .utility) { Self.repackage(source, to: target) }.value
                log?(note)
            }
            let asset = AVURLAsset(url: target)
            let playable = (try? await asset.load(.isPlayable)) ?? false
            let duration = (try? await asset.load(.duration)).map(CMTimeGetSeconds) ?? 0
            guard let index = takes.firstIndex(where: { $0.id == take.id }) else { return }
            takes[index].playable = playable
            takes[index].fileDuration = duration.isFinite ? duration : nil
            log?("Offline test: file \(playable ? "plays" : "does not play") in iOS, \(Int(duration.isFinite ? duration : 0)) s")
            save()
            handOver(takes[index])
            if let checked = takes.first(where: { $0.id == take.id }) {
                onChecked?(checked, checked.keptInDownloads == true)
            }
        }
    }

    /// A whole song whose file plays, about as long as the song, goes to Downloads; its WebM
    /// copy is deleted, and so are the song's unfinished takes.
    private func handOver(_ take: OfflineTake) {
        guard take.isWholeSong, take.playable == true, take.keptInDownloads != true,
              let length = take.fileDuration, take.matchesSong(length: length),
              let onWholeSong, let index = takes.firstIndex(where: { $0.id == take.id }) else { return }
        let file = playURL(of: take)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        onWholeSong(take, file, length)
        takes[index].keptInDownloads = true
        drop(take.videoId)
        if file != url(of: take) { try? FileManager.default.removeItem(at: url(of: take)) }
        save()
    }

    /// Whole songs saved before Downloads existed go there now.
    func handOverSaved() {
        for take in takes { handOver(take) }
    }

    /// Copies the WebM file's Opus packets into a CAF file; returns a line for the log.
    private nonisolated static func repackage(_ source: URL, to target: URL) -> String {
        do {
            let audio = try OpusRepackager.extract(webM: Data(contentsOf: source))
            try OpusRepackager.caf(audio).write(to: target, options: .atomic)
            return "Offline test: repackaged as CAF, \(audio.packets.count) Opus packets, \(Int(audio.seconds)) s"
        } catch {
            return "Offline test: could not repackage (\(error))"
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(takes) { UserDefaults.standard.set(data, forKey: key) }
    }

    // MARK: Playing a saved file

    func play(_ take: OfflineTake) {
        stop()
        let item = AVPlayerItem(url: playURL(of: take))
        let player = AVPlayer(playerItem: item)
        self.player = player
        playingId = take.id
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
        player.play()
        log?("Offline test: playing the saved file of \(take.title.isEmpty ? take.videoId : take.title)")
    }

    func stop() {
        player?.pause()
        player = nil
        playingId = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
    }

    func deleteAll() {
        stop()
        active = [:]
        takes = []
        try? FileManager.default.removeItem(at: folder)
        save()
        log?("Offline test: saved test songs deleted")
    }
}
