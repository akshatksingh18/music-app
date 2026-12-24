import Foundation

/// Reading helpers for the page JSON: finding, walking and reading typed values.
extension CatalogParser {
    /// The first object under `key`, depth first.
    static func first(_ key: String, in root: Any) -> [String: Any]? {
        var found: [String: Any]?
        walk(root) { member, value in
            guard member == key else { return false }
            if found == nil { found = value }
            return true
        }
        return found
    }

    /// The artist and album pages linked from a subtitle's runs.
    static func runLinks(_ textObject: Any?) -> (artist: String?, album: String?) {
        var artist: String?
        var album: String?
        for run in array(dict(textObject)?["runs"]) ?? [] {
            guard let browse = dict(dict(dict(run)?["navigationEndpoint"])?["browseEndpoint"]),
                  let id = string(browse["browseId"]) else { continue }
            let page = string(dict(dict(browse["browseEndpointContextSupportedConfigs"])?["browseEndpointContextMusicConfig"])?["pageType"]) ?? ""
            if page.contains("ALBUM") {
                album = album ?? id
            } else if page.contains("ARTIST") || page.contains("USER_CHANNEL") {
                artist = artist ?? id
            }
        }
        return (artist, album)
    }

    /// A header button that starts a list (an artist's Shuffle or Mix) as a playable item.
    static func buttonItem(_ button: Any?, title: String, artist: String) -> MediaItem? {
        guard let renderer = dict(dict(button)?["buttonRenderer"]),
              let watch = dict(dict(renderer["navigationEndpoint"])?["watchEndpoint"]) ?? dict(dict(renderer["navigationEndpoint"])?["watchPlaylistEndpoint"]),
              let list = string(watch["playlistId"]) else { return nil }
        return MediaItem(kind: .playlist, title: title, artist: artist, videoId: string(watch["videoId"]), playlistId: list)
    }

    /// "2000": a release year, not a name.
    static func isYear(_ text: String) -> Bool {
        text.count == 4 && text.allSatisfy(\.isNumber)
    }

    /// Visits every object member depth first, keys in sorted order so results are stable.
    /// The visitor returns true when it handled the member, which stops the walk going inside.
    static func walk(_ value: Any, _ visit: (String, [String: Any]) -> Bool) {
        if let list = value as? [Any] {
            for element in list { walk(element, visit) }
        } else if let object = value as? [String: Any] {
            for key in object.keys.sorted() {
                guard let child = object[key] else { continue }
                if let member = child as? [String: Any], visit(key, member) { continue }
                walk(child, visit)
            }
        }
    }

    /// The small line over a carousel's title and the picture beside it.
    static func shelfAbout(_ shelf: [String: Any]) -> (line: String?, picture: URL?) {
        guard let header = dict(dict(shelf["header"])?["musicCarouselShelfBasicHeaderRenderer"]) else { return (nil, nil) }
        let line = text(header["strapline"])
        return (line.isEmpty ? nil : line, thumbnail(header))
    }

    static func shelfTitle(_ shelf: [String: Any]) -> String {
        let header = dict(shelf["header"])
        for key in ["musicCarouselShelfBasicHeaderRenderer", "musicImmersiveCarouselShelfBasicHeaderRenderer", "gridHeaderRenderer"] {
            let title = text(dict(header?[key])?["title"])
            if !title.isEmpty { return title }
        }
        return text(shelf["title"])
    }

    /// A shelf's "More" button, else its linked title, else its bottom link (browse pages only).
    static func moreLink(_ shelf: [String: Any]) -> ShelfLink? {
        let header = dict(shelf["header"])
        let basic = dict(header?["musicCarouselShelfBasicHeaderRenderer"]) ?? dict(header?["musicImmersiveCarouselShelfBasicHeaderRenderer"])
        let button = dict(dict(dict(basic?["moreContentButton"])?["buttonRenderer"])?["navigationEndpoint"])
        for endpoint in [button, firstRunEndpoint(basic?["title"]), dict(shelf["bottomEndpoint"])] {
            guard let browse = dict(endpoint?["browseEndpoint"]), let browseId = string(browse["browseId"]) else { continue }
            let config = dict(dict(browse["browseEndpointContextSupportedConfigs"])?["browseEndpointContextMusicConfig"])
            return ShelfLink(browseId: browseId, params: string(browse["params"]), pageType: string(config?["pageType"]))
        }
        return nil
    }

    static func firstRunEndpoint(_ textObject: Any?) -> [String: Any]? {
        dict(dict(array(dict(textObject)?["runs"])?.first)?["navigationEndpoint"])
    }

    static func thumbnail(_ value: [String: Any]) -> URL? {
        let candidates: [Any?] = [
            dict(dict(dict(value["thumbnailRenderer"])?["musicThumbnailRenderer"])?["thumbnail"])?["thumbnails"],
            dict(dict(dict(value["thumbnail"])?["musicThumbnailRenderer"])?["thumbnail"])?["thumbnails"],
            dict(value["thumbnail"])?["thumbnails"],
        ]
        for candidate in candidates {
            guard let list = array(candidate), let last = dict(list.last), var text = string(last["url"]) else { continue }
            if text.hasPrefix("//") { text = "https:" + text }
            return URL(string: text)
        }
        return nil
    }

    /// "3:54" or "1:02:10" as seconds; nil for anything else.
    static func seconds(_ text: String) -> TimeInterval? {
        let pieces = text.split(separator: ":")
        guard (2...3).contains(pieces.count), pieces.dropFirst().allSatisfy({ $0.count == 2 }) else { return nil }
        var total = 0
        for piece in pieces {
            guard let value = Int(piece) else { return nil }
            total = total * 60 + value
        }
        return TimeInterval(total)
    }

    /// "1.4M views", "59K plays", "5.01M monthly audience": counts, not names.
    static func isCount(_ text: String) -> Bool {
        let lower = text.lowercased()
        return ["views", "plays", "audience", "subscribers", "likes", "songs", "tracks"].contains { lower.hasSuffix($0) }
    }

    static func text(_ value: Any?) -> String {
        guard let object = dict(value) else { return "" }
        if let simple = string(object["simpleText"]) { return simple }
        return (array(object["runs"]) ?? []).compactMap { string(dict($0)?["text"]) }.joined()
    }

    static func dict(_ value: Any?) -> [String: Any]? { value as? [String: Any] }
    static func array(_ value: Any?) -> [Any]? { value as? [Any] }
    static func string(_ value: Any?) -> String? { value as? String }

    static func bool(_ value: Any?) -> Bool? {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber { return number.boolValue }
        return nil
    }

    static func number(_ value: Any?) -> Double? {
        if let int = value as? Int { return Double(int) }
        if let int = value as? Int64 { return Double(int) }
        if let double = value as? Double { return double }
        if let number = value as? NSNumber { return number.doubleValue }
        return nil
    }
}
