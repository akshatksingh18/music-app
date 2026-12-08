import Foundation

/// Long playlists: YouTube Music sends the first tracks with the page and the rest in further
/// `browse` answers asked for with a continuation token. Both shapes it has used are read: a
/// `continuationItemRenderer` after the last track (answered by `appendContinuationItemsAction`),
/// and the older `nextContinuationData` on the shelf (answered by `musicPlaylistShelfContinuation`).
extension CatalogParser {
    /// The token for the tracks after these, from a track shelf (or a continuation answer's part).
    static func trackContinuation(shelf: [String: Any]) -> String? {
        if let token = continuationToken(in: array(shelf["contents"]) ?? []) { return token }
        return nextContinuationData(array(shelf["continuations"]))
    }

    /// More tracks of a playlist, and the token for the next ones (nil at the end).
    public static func moreTracks(in root: Any) -> (tracks: [MediaItem], continuation: String?) {
        var batch: [Any]?
        var older: [String: Any]?
        walk(root) { key, value in
            if key == "appendContinuationItemsAction", batch == nil {
                batch = array(value["continuationItems"])
                return true
            }
            if key == "musicPlaylistShelfContinuation" || key == "musicShelfContinuation", older == nil {
                older = value
                return true
            }
            return false
        }
        if let batch {
            return (items(in: batch), continuationToken(in: batch))
        }
        if let older {
            return (items(in: array(older["contents"]) ?? []), nextContinuationData(array(older["continuations"])))
        }
        return ([], nil)
    }

    /// The token of a `continuationItemRenderer` among a list's entries.
    static func continuationToken(in entries: [Any]) -> String? {
        for entry in entries.reversed() {
            guard let renderer = dict(dict(entry)?["continuationItemRenderer"]) else { continue }
            let endpoint = dict(renderer["continuationEndpoint"])
            if let token = string(dict(endpoint?["continuationCommand"])?["token"]) { return token }
        }
        return nil
    }

    static func nextContinuationData(_ continuations: [Any]?) -> String? {
        for entry in continuations ?? [] {
            if let token = string(dict(dict(entry)?["nextContinuationData"])?["continuation"]) { return token }
        }
        return nil
    }
}
