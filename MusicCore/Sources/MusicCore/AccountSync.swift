import Foundation

/// What the YouTube Music account holds of the phone library, as far as the app knows: the
/// likes both sides share, each phone playlist's copy on the account and the albums and
/// playlists saved there. Comparing it with the library gives what to send (`AccountSync`).
public struct AccountMirror: Codable, Equatable, Sendable {
    /// Liked songs (video IDs) both sides have, or that the phone left on purpose.
    public var likes: Set<String> = []
    /// Phone playlists with a copy on the account, by the phone playlist's ID.
    public var playlists: [String: LinkedPlaylist] = [:]
    /// Albums and playlists saved to the account's library, by playlist ID.
    public var saved: Set<String> = []
    /// The account's liked songs were read once: later ones go to the top of Liked songs.
    public var readLikes = false
    /// When each write of the last day went out, for the daily limit.
    public var writes: [Date] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        likes = try container.decodeIfPresent(Set<String>.self, forKey: .likes) ?? []
        playlists = try container.decodeIfPresent([String: LinkedPlaylist].self, forKey: .playlists) ?? [:]
        saved = try container.decodeIfPresent(Set<String>.self, forKey: .saved) ?? []
        readLikes = try container.decodeIfPresent(Bool.self, forKey: .readLikes) ?? false
        writes = try container.decodeIfPresent([Date].self, forKey: .writes) ?? []
    }

    /// A write went out now; writes older than a day are forgotten.
    public mutating func noteWrite(at now: Date) {
        writes = writes.filter { now.timeIntervalSince($0) < AccountSync.day } + [now]
    }

    /// The account's playlist IDs of the phone playlists' copies.
    public var linkedAccountIds: Set<String> { Set(playlists.values.map(\.accountId)) }
}

/// A phone playlist's copy on the account, as last sent.
public struct LinkedPlaylist: Codable, Equatable, Sendable {
    public var accountId: String
    public var name: String
    public var about: String
    public var videoIds: [String]

    public init(accountId: String, name: String, about: String, videoIds: [String]) {
        self.accountId = accountId
        self.name = name
        self.about = about
        self.videoIds = videoIds
    }
}

/// One write to the account, as the website's own buttons make it.
public enum AccountChange: Equatable, Sendable {
    case like(String)
    case unlike(String)
    case createPlaylist(UUID, name: String, about: String, videoIds: [String])
    case renamePlaylist(UUID, accountId: String, name: String, about: String)
    case addToPlaylist(UUID, accountId: String, videoIds: [String])
    case removeFromPlaylist(UUID, accountId: String, videoIds: [String])
    case deletePlaylist(UUID, accountId: String)
    case save(String)
    case unsave(String)

    /// What it does, for Settings.
    public var summary: String {
        switch self {
        case .like: "Liking a song"
        case .unlike: "Unliking a song"
        case .createPlaylist(_, let name, _, _): "Making “\(name)”"
        case .renamePlaylist(_, _, let name, _): "Renaming “\(name)”"
        case .addToPlaylist(_, _, let ids): "Adding \(ids.count) song\(ids.count == 1 ? "" : "s") to a playlist"
        case .removeFromPlaylist(_, _, let ids): "Removing \(ids.count) song\(ids.count == 1 ? "" : "s") from a playlist"
        case .deletePlaylist: "Deleting a playlist"
        case .save: "Saving an album or playlist"
        case .unsave: "Removing an album or playlist"
        }
    }

    /// Whether it takes something off the account (these can wait for Akshat).
    public var removes: Bool {
        switch self {
        case .unlike, .removeFromPlaylist, .deletePlaylist, .unsave: true
        default: false
        }
    }

    /// The phone playlist it belongs to, if any.
    public var playlist: UUID? {
        switch self {
        case .createPlaylist(let id, _, _, _), .renamePlaylist(let id, _, _, _), .addToPlaylist(let id, _, _),
             .removeFromPlaylist(let id, _, _), .deletePlaylist(let id, _):
            id
        default:
            nil
        }
    }
}

/// How the phone library and the account are kept in step (approved by Akshat): the phone's
/// likes, playlists and saved lists go to the account with the website's own requests, a few
/// seconds apart and at most `dailyWrites` a day; the account's new likes come to the phone.
/// Nothing on the phone is removed because of the account.
public enum AccountSync {
    public static let day: TimeInterval = 86_400
    /// Songs per playlist request (made, added or removed).
    public static let batch = 100
    public static let dailyWrites = 200
    public static let spacing: TimeInterval = 3
    /// A pass that would take more than this off the account waits for Akshat.
    public static let unlikeLimit = 25
    public static let deleteLimit = 3
    public static let unsaveLimit = 10
    public static let removeLimit = 100

    /// Phone playlists whose plays are private stay on the phone.
    public static func syncs(_ playlist: LocalPlaylist) -> Bool { !playlist.playsPrivate }

    /// The name the account takes: YouTube refuses `<` and `>`.
    public static func accountName(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: "<", with: "").replacingOccurrences(of: ">", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Playlist" : cleaned
    }

    /// A playlist ID without the `VL` of its browse ID.
    public static func bare(_ playlistId: String) -> String {
        playlistId.hasPrefix("VL") && playlistId.count > 2 ? String(playlistId.dropFirst(2)) : playlistId
    }

    static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }

    static func chunks(_ ids: [String]) -> [[String]] {
        stride(from: 0, to: ids.count, by: batch).map { Array(ids[$0..<min($0 + batch, ids.count)]) }
    }

    /// Everything the account still needs, first what is quick and recent: playlists (newest
    /// edit first), saved lists, unlikes, then likes newest first, so a fresh tap goes before
    /// the rest of a first catch-up.
    public static func changes(library: LocalLibrary, mirror: AccountMirror) -> [AccountChange] {
        var result: [AccountChange] = []
        let lists = library.playlists.filter(syncs).sorted { $0.updated > $1.updated }
        for list in lists {
            let ids = unique(list.items.compactMap(\.videoId))
            let name = accountName(list.name)
            let about = list.about?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard let linked = mirror.playlists[list.id.uuidString] else {
                result.append(.createPlaylist(list.id, name: name, about: about, videoIds: Array(ids.prefix(batch))))
                continue
            }
            if linked.name != name || linked.about != about {
                result.append(.renamePlaylist(list.id, accountId: linked.accountId, name: name, about: about))
            }
            let there = Set(linked.videoIds)
            for part in chunks(ids.filter { !there.contains($0) }) {
                result.append(.addToPlaylist(list.id, accountId: linked.accountId, videoIds: part))
            }
            let wanted = Set(ids)
            for part in chunks(linked.videoIds.filter { !wanted.contains($0) }) {
                result.append(.removeFromPlaylist(list.id, accountId: linked.accountId, videoIds: part))
            }
        }
        let kept = Set(lists.map(\.id.uuidString))
        for (key, linked) in mirror.playlists.sorted(by: { $0.key < $1.key }) where !kept.contains(key) {
            if let id = UUID(uuidString: key) { result.append(.deletePlaylist(id, accountId: linked.accountId)) }
        }

        let linkedIds = mirror.linkedAccountIds
        let saved = unique(library.saved.compactMap { $0.playlistId.map(bare) }).filter { !linkedIds.contains($0) }
        result += saved.filter { !mirror.saved.contains($0) }.map(AccountChange.save)
        result += mirror.saved.subtracting(saved).sorted().map(AccountChange.unsave)

        let liked = unique(library.liked.compactMap(\.videoId))
        result += mirror.likes.subtracting(liked).sorted().map(AccountChange.unlike)
        result += liked.filter { !mirror.likes.contains($0) }.map(AccountChange.like)
        return result
    }

    /// Why these changes wait for Akshat (they would take much off the account), or nil.
    public static func held(_ changes: [AccountChange]) -> String? {
        var unlikes = 0, deletes = 0, unsaves = 0, removed = 0
        for change in changes {
            switch change {
            case .unlike: unlikes += 1
            case .deletePlaylist: deletes += 1
            case .unsave: unsaves += 1
            case .removeFromPlaylist(_, _, let ids): removed += ids.count
            default: break
            }
        }
        var parts: [String] = []
        if unlikes > unlikeLimit { parts.append("unlike \(unlikes) songs") }
        if deletes > deleteLimit { parts.append("delete \(deletes) playlists") }
        if unsaves > unsaveLimit { parts.append("remove \(unsaves) saved albums and playlists") }
        if removed > removeLimit { parts.append("take \(removed) songs out of playlists") }
        guard !parts.isEmpty else { return nil }
        return "Sync would " + parts.joined(separator: ", ") + " on the account."
    }

    /// Keeps the account as it is for these changes' removals: they are forgotten, not sent,
    /// so the next read of the account brings its likes back to the phone.
    public static func forgetRemovals(_ changes: [AccountChange], in mirror: inout AccountMirror) {
        for change in changes {
            switch change {
            case .unlike(let id): mirror.likes.remove(id)
            case .unsave(let id): mirror.saved.remove(id)
            case .deletePlaylist(let id, _): mirror.playlists[id.uuidString] = nil
            case .removeFromPlaylist(let id, _, let ids):
                mirror.playlists[id.uuidString]?.videoIds.removeAll { ids.contains($0) }
            default: break
            }
        }
    }

    /// Records a change the account took (`createdId`: a new playlist's ID).
    public static func apply(_ change: AccountChange, to mirror: inout AccountMirror, createdId: String? = nil) {
        switch change {
        case .like(let id): mirror.likes.insert(id)
        case .unlike(let id): mirror.likes.remove(id)
        case .createPlaylist(let id, let name, let about, let ids):
            guard let createdId else { return }
            mirror.playlists[id.uuidString] = LinkedPlaylist(accountId: bare(createdId), name: name, about: about, videoIds: ids)
        case .renamePlaylist(let id, _, let name, let about):
            mirror.playlists[id.uuidString]?.name = name
            mirror.playlists[id.uuidString]?.about = about
        case .addToPlaylist(let id, _, let ids):
            mirror.playlists[id.uuidString]?.videoIds += ids
        case .removeFromPlaylist(let id, _, let ids):
            mirror.playlists[id.uuidString]?.videoIds.removeAll { ids.contains($0) }
        case .deletePlaylist(let id, _): mirror.playlists[id.uuidString] = nil
        case .save(let id): mirror.saved.insert(id)
        case .unsave(let id): mirror.saved.remove(id)
        }
    }

    /// When the next write may go out (nil: now): `spacing` after the last, and no more than
    /// `dailyWrites` in a day.
    public static func nextWrite(after writes: [Date], now: Date) -> Date? {
        let recent = writes.filter { now.timeIntervalSince($0) < day }
        if recent.count >= dailyWrites, let oldest = recent.min() { return oldest.addingTimeInterval(day) }
        if let last = recent.max(), now.timeIntervalSince(last) < spacing { return last.addingTimeInterval(spacing) }
        return nil
    }

    /// Whether a page of the account's liked songs (newest first) has any the app has not seen;
    /// after the first full read, reading stops at the first page without one.
    public static func hasUnseen(_ items: [MediaItem], library: LocalLibrary, mirror: AccountMirror) -> Bool {
        let local = Set(library.liked.compactMap(\.videoId))
        return items.contains { item in
            guard let id = item.videoId else { return false }
            return !mirror.likes.contains(id) && !local.contains(id)
        }
    }

    /// Brings in the account's liked songs (newest first) that the phone has not seen: at the end
    /// of Liked songs the first time, at the top later. Songs the phone unliked stay unliked.
    /// Returns how many were added.
    @discardableResult
    public static func mergeLikes(_ items: [MediaItem], into library: inout LocalLibrary, mirror: inout AccountMirror) -> Int {
        let local = Set(library.liked.compactMap(\.videoId))
        var fresh: [MediaItem] = []
        var seen = Set<String>()
        for item in items {
            guard let id = item.videoId, seen.insert(id).inserted, !mirror.likes.contains(id) else { continue }
            mirror.likes.insert(id)
            if !local.contains(id) { fresh.append(item) }
        }
        if mirror.readLikes {
            library.liked.insert(contentsOf: fresh, at: 0)
        } else {
            library.liked.append(contentsOf: fresh)
        }
        mirror.readLikes = true
        return fresh.count
    }

    // MARK: Requests

    /// The endpoint and body for a change; nil when there is nothing to send (no song of a
    /// removal is on the account). `setVideoIds`: each song's entries in the account playlist.
    public static func request(for change: AccountChange, setVideoIds: [String: [String]] = [:]) -> (endpoint: String, body: [String: Any])? {
        func edit(_ accountId: String, _ actions: [[String: Any]]) -> (endpoint: String, body: [String: Any])? {
            if actions.isEmpty { return nil }
            let body: [String: Any] = ["playlistId": bare(accountId), "actions": actions]
            return ("browse/edit_playlist", body)
        }
        switch change {
        case .like(let id):
            return ("like/like", ["target": ["videoId": id] as [String: Any]])
        case .unlike(let id):
            return ("like/removelike", ["target": ["videoId": id] as [String: Any]])
        case .createPlaylist(_, let name, let about, let ids):
            return ("playlist/create", ["title": name, "description": about, "privacyStatus": "PRIVATE", "videoIds": ids])
        case .renamePlaylist(_, let accountId, let name, let about):
            var actions: [[String: Any]] = [["action": "ACTION_SET_PLAYLIST_NAME", "playlistName": name]]
            if !about.isEmpty { actions.append(["action": "ACTION_SET_PLAYLIST_DESCRIPTION", "playlistDescription": about]) }
            return edit(accountId, actions)
        case .addToPlaylist(_, let accountId, let ids):
            let actions = ids.map { id -> [String: Any] in
                ["action": "ACTION_ADD_VIDEO", "addedVideoId": id, "dedupeOption": "DEDUPE_OPTION_SKIP"]
            }
            return edit(accountId, actions)
        case .removeFromPlaylist(_, let accountId, let ids):
            let actions: [[String: Any]] = ids.flatMap { id in
                (setVideoIds[id] ?? []).map { setId -> [String: Any] in
                    ["action": "ACTION_REMOVE_VIDEO", "setVideoId": setId, "removedVideoId": id]
                }
            }
            return edit(accountId, actions)
        case .deletePlaylist(_, let accountId):
            return ("playlist/delete", ["playlistId": bare(accountId)])
        case .save(let id):
            return ("like/like", ["target": ["playlistId": id] as [String: Any]])
        case .unsave(let id):
            return ("like/removelike", ["target": ["playlistId": id] as [String: Any]])
        }
    }

    public enum Answer: Equatable, Sendable {
        case done(createdId: String?)
        case refused(String)
    }

    /// Whether the account took the change, read from YouTube Music's answer. An answer that
    /// only opens a dialog (YouTube asks to confirm) is a refusal.
    public static func answer(to change: AccountChange, _ root: Any) -> Answer {
        let object = root as? [String: Any] ?? [:]
        if let first = (object["actions"] as? [Any])?.first as? [String: Any], first["showEngagementPanelEndpoint"] != nil {
            return .refused("YouTube Music asked to confirm")
        }
        switch change {
        case .createPlaylist:
            guard let id = object["playlistId"] as? String, !id.isEmpty else { return .refused("no playlist in the answer") }
            return .done(createdId: id)
        case .renamePlaylist, .addToPlaylist, .removeFromPlaylist:
            let status = object["status"] as? String ?? ""
            return status.contains("SUCCEEDED") ? .done(createdId: nil) : .refused("YouTube Music answered \(status.isEmpty ? "without a status" : status)")
        default:
            return .done(createdId: nil)
        }
    }

    /// Each song's entries (`setVideoId`) in an account playlist page, which a removal names.
    public static func setVideoIds(in root: Any) -> [String: [String]] {
        var found: [String: [String]] = [:]
        func note(_ videoId: String?, _ setId: String?) {
            guard let videoId, let setId, !videoId.isEmpty, !setId.isEmpty else { return }
            if !(found[videoId] ?? []).contains(setId) { found[videoId, default: []].append(setId) }
        }
        func walk(_ value: Any) {
            if let dict = value as? [String: Any] {
                if let data = dict["playlistItemData"] as? [String: Any] {
                    note(data["videoId"] as? String, data["playlistSetVideoId"] as? String)
                }
                if let edit = dict["playlistEditEndpoint"] as? [String: Any],
                   let action = (edit["actions"] as? [Any])?.first as? [String: Any],
                   action["action"] as? String == "ACTION_REMOVE_VIDEO" {
                    note(action["removedVideoId"] as? String, action["setVideoId"] as? String)
                }
                for child in dict.values { walk(child) }
            } else if let array = value as? [Any] {
                for child in array { walk(child) }
            }
        }
        walk(root)
        return found
    }
}
