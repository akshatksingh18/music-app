import Foundation
import MusicCore
import Observation
import Security

/// Sends finished listens to ListenBrainz (approved by Akshat): each song that passes
/// `ScrobbleRule` goes into a queue kept on the phone and is sent with the user token, which is
/// kept in the keychain. Nothing is sent until a token is connected in Settings, while the
/// switch is off, or in a private session. Listens wait in the queue when sending fails.
@MainActor
@Observable
final class Scrobbler {
    private static let enabledKey = "scrobbling"
    private static let userKey = "scrobblingUser"
    private static let queueKey = "scrobbleQueue"

    var isEnabled = UserDefaults.standard.bool(forKey: Scrobbler.enabledKey) {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled { flush() }
        }
    }
    /// The ListenBrainz account the token belongs to (shown in Settings only).
    private(set) var userName = UserDefaults.standard.string(forKey: Scrobbler.userKey)
    private(set) var queue: ScrobbleQueue
    /// The queue launch could not read (an early launch can read no settings): read again in front.
    @ObservationIgnored private var queueUnread: Bool
    /// The last problem, for Settings.
    private(set) var problem: String?
    private(set) var isSending = false
    var isConnected: Bool { userName != nil && TokenStore.read() != nil }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private static var client: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1"
    }

    // MARK: Listening

    /// A song passed the scrobble rule; `startedAt` is when it began.
    func add(_ item: MediaItem, startedAt: Date) {
        guard isEnabled, isConnected else { return }
        queue.add(Scrobble(item: item, listenedAt: startedAt))
        saveQueue()
        flush()
    }

    /// The song that started, for the profile's Playing now (not kept, not retried).
    func playingNow(_ item: MediaItem) {
        guard isEnabled, let token = TokenStore.read(),
              let body = try? ListenBrainz.playingNowBody(item, client: Self.client) else { return }
        Task { _ = try? await Self.post(body, token: token) }
    }

    /// Sends what is waiting, a batch at a time, until the queue is empty or a send fails.
    func flush() {
        guard isEnabled, !isSending, !queue.pending.isEmpty, let token = TokenStore.read() else { return }
        isSending = true
        Task {
            defer { isSending = false }
            while isEnabled, !queue.pending.isEmpty {
                let batch = queue.nextBatch
                guard let body = try? ListenBrainz.submitBody(batch, client: Self.client) else {
                    queue.remove(batch)
                    continue
                }
                let status: Int
                do {
                    status = try await Self.post(body, token: token)
                } catch {
                    problem = "Not sent: no connection. Listens wait on the phone."
                    break
                }
                switch ListenBrainz.outcome(status: status) {
                case .sent:
                    queue.remove(batch)
                    problem = nil
                case .dropped:
                    // One bad listen fails the whole request: the batch is tried one at a time.
                    if queue.refused(batch) > 0 {
                        problem = "ListenBrainz refused a listen of \(batch[0].title) (status \(status))."
                    }
                case .tokenRejected:
                    problem = "ListenBrainz did not accept the token. Connect again in Settings."
                case .retryLater:
                    problem = "ListenBrainz is busy (status \(status)). Listens wait on the phone."
                }
                saveQueue()
                guard ListenBrainz.outcome(status: status) != .tokenRejected,
                      ListenBrainz.outcome(status: status) != .retryLater else { break }
            }
        }
    }

    // MARK: Connecting

    /// Checks the token with ListenBrainz; keeps it and turns sending on when it is valid.
    func connect(token: String) async -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        var request = URLRequest(url: ListenBrainz.validateURL)
        request.setValue(ListenBrainz.authorization(token: trimmed), forHTTPHeaderField: "Authorization")
        guard let answer = try? await Self.session.data(for: request) else {
            problem = "Could not reach ListenBrainz."
            return false
        }
        guard let name = ListenBrainz.userName(validation: answer.0) else {
            problem = "ListenBrainz did not accept that token."
            return false
        }
        guard TokenStore.save(trimmed) else {
            problem = "Could not keep the token on this phone."
            return false
        }
        userName = name
        UserDefaults.standard.set(name, forKey: Self.userKey)
        problem = nil
        isEnabled = true
        return true
    }

    /// Forgets the token and the listens not yet sent.
    func disconnect() {
        TokenStore.delete()
        userName = nil
        UserDefaults.standard.removeObject(forKey: Self.userKey)
        isEnabled = false
        queue.removeAll()
        saveQueue()
        problem = nil
    }

    // MARK: Storage and requests

    private static func post(_ body: Data, token: String) async throws -> Int {
        var request = URLRequest(url: ListenBrainz.submitURL)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(ListenBrainz.authorization(token: token), forHTTPHeaderField: "Authorization")
        let (_, response) = try await session.data(for: request)
        return (response as? HTTPURLResponse)?.statusCode ?? 0
    }

    init() {
        let saved = Self.loadQueue()
        queue = saved ?? ScrobbleQueue()
        queueUnread = saved == nil
    }

    private static func loadQueue() -> ScrobbleQueue? {
        UserDefaults.standard.data(forKey: queueKey).flatMap { try? JSONDecoder().decode(ScrobbleQueue.self, from: $0) }
    }

    /// Reads what launch could not: the account (so listens count again this session) and the
    /// waiting listens, ahead of any added since.
    func readAgain() {
        if userName == nil, let name = UserDefaults.standard.string(forKey: Self.userKey) {
            userName = name
            isEnabled = UserDefaults.standard.bool(forKey: Self.enabledKey)
        }
        guard queueUnread else { return }
        queueUnread = false
        if let saved = Self.loadQueue() { queue = queue.recovered(saved) }
        saveQueue()
        flush()
    }

    private func saveQueue() {
        guard !queueUnread else { return }
        if let data = try? JSONEncoder().encode(queue) { UserDefaults.standard.set(data, forKey: Self.queueKey) }
    }
}

/// The ListenBrainz user token, in the keychain (this phone only, readable after first unlock
/// so locked playback can send).
enum TokenStore {
    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "MusicApp.listenbrainz",
        kSecAttrAccount as String: "token",
    ]

    static func read() -> String? {
        var search = query
        search[kSecReturnData as String] = true
        search[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) -> Bool {
        delete()
        var item = query
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}

extension MusicService {
    /// A song played long enough to scrobble (not in a private session or list, or when hidden).
    func scrobble(_ item: MediaItem, startedAt: Date) {
        guard !isPrivate, !library.isBlocked(item), !playsPrivately(item) else { return }
        scrobbler.add(item, startedAt: startedAt)
    }
}
