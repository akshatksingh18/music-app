import Foundation
import MusicCore
import Observation

/// Keeps the spare account's likes, playlists and saved lists in step with the phone library
/// (Settings → Account sync; approved by Akshat). Each change goes through the page
/// with the request the website's own button sends, a few seconds apart and at most
/// `AccountSync.dailyWrites` a day, only while the app is open, online and signed in. The
/// account's new likes come to the phone; nothing on the phone is removed because of it. What
/// the account holds is kept in `account-sync.json` (`AccountMirror`).
@MainActor
@Observable
final class AccountSyncer {
    static let enabledKey = "accountSync"
    /// How often the account's liked songs are read while the app is open (and on each open).
    /// Mostly one page: older pages are read only while they hold likes not seen before.
    static let readEvery: TimeInterval = 5 * 60

    var isEnabled = UserDefaults.standard.bool(forKey: AccountSyncer.enabledKey) {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            problem = nil
            if isEnabled { syncNow() } else { stop() }
        }
    }
    private(set) var mirror: AccountMirror
    /// What it is doing or waiting for, for Settings.
    private(set) var status: String?
    /// The last failure, for Settings.
    private(set) var problem: String?
    /// Removals that wait for Akshat (`AccountSync.held`).
    private(set) var held: String?
    /// Changes still to send.
    private(set) var pending = 0
    private(set) var isWorking = false
    private(set) var lastInStep: Date?

    @ObservationIgnored weak var music: MusicService?
    @ObservationIgnored var log: ((String) -> Void)?
    /// The file could not be read at launch (before the first unlock): nothing syncs until it is.
    @ObservationIgnored private var mirrorUnread = false
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Reads the account's likes every `readEvery` while the app runs (a pass in the background
    /// stops at its blocker).
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var again = false
    /// Which pass is current, so a stopped pass that ends late leaves the new one alone.
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var wantsRead = true
    @ObservationIgnored private var lastRead: Date?
    @ObservationIgnored private var retryAt: Date?
    @ObservationIgnored private var backoff: TimeInterval = 120
    @ObservationIgnored private var removalsAllowed = false
    /// Read all of the account's likes next time, not only the newest.
    @ObservationIgnored private var readAll = false
    /// The change YouTube Music refused last and how often in a row; one refused three times is
    /// skipped, but no more than three in a row (then it is YouTube refusing everything).
    @ObservationIgnored private var refusals: (change: AccountChange, count: Int)?
    @ObservationIgnored private var skippedInRow = 0

    init() {
        switch Self.load() {
        case .some(let saved): mirror = saved
        case .none:
            mirror = AccountMirror()
            mirrorUnread = FileManager.default.fileExists(atPath: Self.fileURL.path)
        }
    }

    // MARK: Triggers

    /// The library changed, the page loaded, the connection came back or the app came to the
    /// front: send what is new. `read` also reads the account's likes now.
    func kick(read: Bool = false) {
        if read { wantsRead = true }
        guard isEnabled, !mirrorUnread else { return }
        if task != nil {
            again = true
            return
        }
        generation += 1
        let current = generation
        task = Task { [weak self] in
            await self?.run()
            guard let self, self.generation == current else { return }
            self.task = nil
            if self.again {
                self.again = false
                self.kick()
            }
        }
    }

    /// Settings → Sync now: reads the account and sends what waits, without waiting out a failure.
    func syncNow() {
        stop()
        retryAt = nil
        backoff = 120
        problem = nil
        kick(read: true)
    }

    /// Sends the removals held back (`held`) this time.
    func allowRemovals() {
        removalsAllowed = true
        held = nil
        kick()
    }

    /// Keeps the account as it is for the held removals; its likes come back to the phone.
    func keepAccount() {
        guard let library = music?.library.library else { return }
        let changes = AccountSync.changes(library: library, mirror: mirror)
        AccountSync.forgetRemovals(changes, in: &mirror)
        saveMirror()
        held = nil
        readAll = true
        kick(read: true)
    }

    /// Forgets what the account holds, so the next sync compares everything again (sending
    /// only what is missing; a phone playlist's copy is made again).
    func forget() {
        stop()
        mirror = AccountMirror()
        saveMirror()
        lastInStep = nil
        kick(read: true)
    }

    /// The app came to the front: the file launch could not read is read, and the account's likes.
    func readAgain() {
        if mirrorUnread, let saved = Self.load() {
            mirror = saved
            mirrorUnread = false
        } else if mirrorUnread, !FileManager.default.fileExists(atPath: Self.fileURL.path) {
            mirrorUnread = false
        }
        kick(read: true)
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.readEvery))
                guard let self else { return }
                if self.isEnabled { self.kick(read: true) }
            }
        }
    }

    private func stop() {
        generation += 1
        task?.cancel()
        task = nil
        again = false
        isWorking = false
        status = nil
        held = nil
    }

    // MARK: The pass

    private func run() async {
        isWorking = true
        defer { isWorking = false }
        while !Task.isCancelled, isEnabled, let music {
            if let reason = blocker(music) {
                status = reason
                return
            }
            if let retryAt, retryAt > Date() {
                status = "Trying again at \(retryAt.formatted(date: .omitted, time: .shortened))"
                guard await pause(until: retryAt) else { return }
                continue
            }
            if wantsRead || (lastRead.map { Date().timeIntervalSince($0) > Self.readEvery } ?? true) {
                do {
                    try await readLikes(music)
                } catch {
                    failed("Could not read the account's liked songs (\(PlayerController.describe(error)))")
                    continue
                }
            }
            var changes = AccountSync.changes(library: music.library.library, mirror: mirror)
            if !removalsAllowed, let reason = AccountSync.held(changes) {
                // The rest goes on; the removals wait for Akshat.
                held = reason
                changes.removeAll(where: \.removes)
            } else {
                held = nil
            }
            pending = changes.count
            guard let next = changes.first else {
                if held == nil {
                    status = nil
                    removalsAllowed = false
                    lastInStep = Date()
                } else {
                    status = "Removals wait for you"
                }
                return
            }
            if let wait = AccountSync.nextWrite(after: mirror.writes, now: Date()) {
                if wait.timeIntervalSinceNow > 60 {
                    status = "Daily limit reached; carries on at \(wait.formatted(date: .omitted, time: .shortened))"
                }
                guard await pause(until: wait) else { return }
                continue
            }
            do {
                try await send(next, music)
                backoff = 120
                problem = nil
                refusals = nil
                skippedInRow = 0
            } catch is SyncError where skip(next) {
                continue
            } catch {
                failed("\(next.summary) failed (\(PlayerController.describe(error)))", change: next)
            }
        }
    }

    /// Why nothing can be sent now, or nil.
    private func blocker(_ music: MusicService) -> String? {
        let player = music.player
        if music.library.fileUnread { return "Waiting for the library to be read" }
        if player.settings.offlineMode { return "Offline mode is on" }
        if !player.isOnline { return "Waiting for a connection" }
        if player.isBackground { return "Carries on when the app is open" }
        if music.readySince == nil || player.isLoading { return "Waiting for YouTube Music to load" }
        if !player.state.loggedIn { return "Waiting for the spare account's sign-in" }
        return nil
    }

    /// Sleeps until `date`; false when the pass was stopped meanwhile.
    private func pause(until date: Date) async -> Bool {
        let seconds = max(0.5, date.timeIntervalSinceNow)
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    /// Notes a refusal; true when the change is now skipped (counted as sent).
    private func skip(_ change: AccountChange) -> Bool {
        let count = (refusals?.change == change ? refusals?.count ?? 0 : 0) + 1
        refusals = (change, count)
        guard count >= 3, skippedInRow < 3 else { return false }
        if case .createPlaylist = change { return false }
        AccountSync.apply(change, to: &mirror)
        saveMirror()
        refusals = nil
        skippedInRow += 1
        log?("Account sync: skipped after three refusals: \(change.summary)")
        return true
    }

    private func failed(_ reason: String, change: AccountChange? = nil) {
        // A pass stopped from Settings ends quietly.
        guard !Task.isCancelled else { return }
        problem = reason
        log?("Account sync: \(reason)")
        // The account's copy of a phone playlist is gone (deleted on the laptop): made again.
        if let change, let id = change.playlist, reason.contains("404") {
            mirror.playlists[id.uuidString] = nil
            saveMirror()
            return
        }
        retryAt = Date().addingTimeInterval(backoff)
        backoff = min(backoff * 2, 3_600)
    }

    private func send(_ change: AccountChange, _ music: MusicService) async throws {
        var entries: [String: [String]] = [:]
        if case .removeFromPlaylist(_, let accountId, _) = change {
            entries = try await music.accountPlaylistEntries(accountId)
        }
        guard let request = AccountSync.request(for: change, setVideoIds: entries) else {
            // None of the songs is on the account's copy any more.
            AccountSync.apply(change, to: &mirror)
            saveMirror()
            return
        }
        status = change.summary
        let text = try await music.player.request(request.endpoint, body: request.body)
        mirror.noteWrite(at: Date())
        let root = try CatalogParser.object(from: Data(text.utf8))
        switch AccountSync.answer(to: change, root) {
        case .done(let created):
            AccountSync.apply(change, to: &mirror, createdId: created)
            saveMirror()
        case .refused(let reason):
            saveMirror()
            throw SyncError(message: reason)
        }
    }

    /// Reads the account's liked songs, newest first: all of them the first time, later only
    /// until a page brings nothing new; new ones join the phone's liked songs.
    private func readLikes(_ music: MusicService) async throws {
        status = "Reading the account's liked songs"
        let first = !mirror.readLikes || readAll
        var page = try await music.collection("VLLM")
        var items = page.tracks
        var unseen = AccountSync.hasUnseen(page.tracks, library: music.library.library, mirror: mirror)
        var pages = 1
        while let token = page.continuation, pages < 60, first || unseen {
            let (tracks, next) = try await music.moreTracks(token)
            guard !tracks.isEmpty, next != token else { break }
            items += tracks
            unseen = AccountSync.hasUnseen(tracks, library: music.library.library, mirror: mirror)
            page.continuation = next
            pages += 1
        }
        try Task.checkCancellation()
        var mirror = self.mirror
        let added = music.library.update { AccountSync.mergeLikes(items, into: &$0, mirror: &mirror) }
        self.mirror = mirror
        saveMirror()
        wantsRead = false
        readAll = false
        lastRead = Date()
        if added > 0 { log?("Account sync: \(added) liked song\(added == 1 ? "" : "s") came from the account") }
    }

    struct SyncError: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    // MARK: File

    nonisolated static var fileURL: URL {
        let folder = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))
            ?? FileManager.default.temporaryDirectory
        return folder.appendingPathComponent("account-sync.json")
    }

    private static func load() -> AccountMirror? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? JSONDecoder().decode(AccountMirror.self, from: data)
    }

    private func saveMirror() {
        guard !mirrorUnread, let data = try? JSONEncoder().encode(mirror) else { return }
        do {
            try data.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            log?("Account sync: could not save what the account holds (\(error.localizedDescription))")
        }
    }
}

extension MusicService {
    /// Each song's entries in one of the account's playlists, which removing it names.
    func accountPlaylistEntries(_ accountId: String) async throws -> [String: [String]] {
        let browseId = "VL" + AccountSync.bare(accountId)
        var (entries, token) = try await fetch("browse", ["browseId": browseId]) { root in
            (AccountSync.setVideoIds(in: root), CatalogParser.collection(in: root)?.continuation)
        }
        var pages = 1
        while let current = token, pages < 60 {
            let (more, next) = try await fetch("browse", ["continuation": current]) { root in
                (AccountSync.setVideoIds(in: root), CatalogParser.moreTracks(in: root).continuation)
            }
            entries.merge(more) { $0 + $1 }
            token = next == current ? nil : next
            pages += 1
        }
        return entries
    }
}
