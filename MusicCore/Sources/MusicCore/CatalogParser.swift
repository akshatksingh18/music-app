import Foundation

/// Reads YouTube Music's own API responses (browse, search, next) into catalogue models.
///
/// Written for this app; the approach (walk the response tree for the item renderers, classify
/// each by its endpoint and page type) and the search filter values follow Kaset
/// (github.com/sozercan/kaset, MIT licence). The responses change shape now and then, so every
/// read is tolerant: a missing field drops that field or item, never the whole page.
public enum CatalogParser {
    public static func object(from data: Data) throws -> Any {
        try JSONSerialization.jsonObject(with: data)
    }

    // MARK: Pages

    /// The titled shelves of a home, mood or library page, in page order.
    public static func shelves(in root: Any) -> [Shelf] {
        var shelves: [Shelf] = []
        walk(root) { key, value in
            guard shelfKeys.contains(key) else { return false }
            let children = array(value["contents"]) ?? array(value["items"]) ?? []
            let shelfItems = CatalogParser.items(in: children)
            guard !shelfItems.isEmpty else { return true }
            let rows = children.filter { ($0 as? [String: Any])?["musicResponsiveListItemRenderer"] != nil }.count
            shelves.append(Shelf(title: shelfTitle(value), items: shelfItems, style: rows * 2 > children.count ? .rows : .cards))
            return true
        }
        return shelves
    }

    /// Every item on a page, in page order, without the shelves around them.
    public static func items(in root: Any) -> [MediaItem] {
        var found: [MediaItem] = []
        walk(root) { key, value in
            guard itemKeys.contains(key) else { return false }
            if let parsed = CatalogParser.item(key: key, value) { found.append(parsed) }
            return true
        }
        return found
    }

    /// The "All" search page: the top result and the rest grouped by kind.
    public static func searchResults(in root: Any) -> SearchResults {
        let found = items(in: root)
        var topCard: [String: Any]?
        walk(root) { key, value in
            guard key == "musicCardShelfRenderer" else { return false }
            if topCard == nil { topCard = value }
            return true
        }
        var results = SearchResults(top: topCard.flatMap { CatalogParser.item(key: "musicCardShelfRenderer", $0) })
        for item in found where item.id != results.top?.id {
            switch item.kind {
            case .song: results.songs.append(item)
            case .video: results.videos.append(item)
            case .album: results.albums.append(item)
            case .artist: results.artists.append(item)
            case .playlist: results.playlists.append(item)
            case .unknown: break
            }
        }
        return results
    }

    /// The play queue from a `next` response.
    public static func queue(in root: Any) -> QueuePage? {
        var panel: [String: Any]?
        walk(root) { key, value in
            guard key == "playlistPanelRenderer" else { return false }
            if panel == nil { panel = value }
            return true
        }
        guard let panel else { return nil }
        var entries: [QueueEntry] = []
        for (index, element) in (array(panel["contents"]) ?? []).enumerated() {
            guard let wrapper = element as? [String: Any] else { continue }
            let video = dict(wrapper["playlistPanelVideoRenderer"])
                ?? dict(dict(dict(wrapper["playlistPanelVideoWrapperRenderer"])?["primaryRenderer"])?["playlistPanelVideoRenderer"])
            guard let video, let entry = CatalogParser.queueItem(video) else { continue }
            entries.append(QueueEntry(item: entry, isCurrent: bool(video["selected"]) ?? false, index: index))
        }
        return QueuePage(playlistId: string(panel["playlistId"]), entries: entries)
    }

    /// Moods and genres, grouped as on YouTube Music's page.
    public static func moodGroups(in root: Any) -> [MoodGroup] {
        var groups: [MoodGroup] = []
        walk(root) { key, value in
            guard key == "gridRenderer" else { return false }
            let moods = (array(value["items"]) ?? []).compactMap { element -> Mood? in
                guard let button = dict((element as? [String: Any])?["musicNavigationButtonRenderer"]),
                      let browse = dict(dict(button["clickCommand"])?["browseEndpoint"]),
                      let browseId = string(browse["browseId"]) else { return nil }
                let color = number(dict(button["solid"])?["leftStripeColor"]).map { UInt32(truncatingIfNeeded: Int64($0)) } ?? 0
                return Mood(title: text(button["buttonText"]), browseId: browseId, params: string(browse["params"]), color: color)
            }
            if !moods.isEmpty {
                groups.append(MoodGroup(title: text(dict(dict(value["header"])?["gridHeaderRenderer"])?["title"]), moods: moods))
            }
            return true
        }
        return groups
    }

    // MARK: Items

    static let shelfKeys: Set<String> = [
        "musicCarouselShelfRenderer", "musicShelfRenderer", "gridRenderer",
        "musicImmersiveCarouselShelfRenderer", "musicPlaylistShelfRenderer",
    ]
    static let itemKeys: Set<String> = ["musicTwoRowItemRenderer", "musicResponsiveListItemRenderer", "musicCardShelfRenderer"]
    static let typeLabels: Set<String> = [
        "Song", "Video", "Album", "Artist", "Playlist", "EP", "Single", "Episode", "Podcast", "Profile", "Station",
    ]

    static func item(key: String, _ value: [String: Any]) -> MediaItem? {
        var title = ""
        var subtitle: Any?
        var endpoint: [String: Any]?
        var duration: TimeInterval?
        switch key {
        case "musicTwoRowItemRenderer":
            title = text(value["title"])
            subtitle = value["subtitle"]
            endpoint = dict(value["navigationEndpoint"]) ?? firstRunEndpoint(value["title"])
        case "musicResponsiveListItemRenderer":
            let columns = (array(value["flexColumns"]) ?? []).map { dict(dict($0)?["musicResponsiveListItemFlexColumnRenderer"])?["text"] }
            title = text(columns.first ?? nil)
            subtitle = columns.count > 1 ? columns[1] : nil
            endpoint = dict(value["navigationEndpoint"]) ?? firstRunEndpoint(columns.first ?? nil)
            if endpoint == nil, let videoId = string(dict(value["playlistItemData"])?["videoId"]) {
                endpoint = ["watchEndpoint": ["videoId": videoId]]
            }
            if let fixed = (array(value["fixedColumns"]) ?? []).first {
                duration = seconds(text(dict(dict(fixed)?["musicResponsiveListItemFixedColumnRenderer"])?["text"]))
            }
        case "musicCardShelfRenderer":
            title = text(value["title"])
            subtitle = value["subtitle"]
            endpoint = dict(value["onTap"]) ?? firstRunEndpoint(value["title"])
        default:
            return nil
        }
        guard !title.isEmpty else { return nil }

        var parts = text(subtitle).components(separatedBy: " • ").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        if let first = parts.first, typeLabels.contains(first) { parts.removeFirst() }
        if let last = parts.last, let length = seconds(last) {
            duration = duration ?? length
            parts.removeLast()
        }

        var item = MediaItem(kind: .unknown, title: title, subtitle: parts.joined(separator: " • "), thumbnail: thumbnail(value), duration: duration)
        classify(&item, endpoint: endpoint)
        if let play = dict(dict(dict(dict(value["thumbnailOverlay"] ?? value["overlay"])?["musicItemThumbnailOverlayRenderer"])?["content"])?["musicPlayButtonRenderer"])?["playNavigationEndpoint"] {
            if let list = string(dict(dict(play)?["watchPlaylistEndpoint"])?["playlistId"]) { item.playlistId = list }
            if item.videoId == nil, let video = string(dict(dict(play)?["watchEndpoint"])?["videoId"]) { item.videoId = video }
        }
        if item.kind == .unknown, item.playlistId != nil { item.kind = .playlist }
        guard item.kind != .unknown else { return nil }

        let people = parts.first.map { isCount($0) ? "" : $0 } ?? ""
        item.artist = item.kind == .artist ? item.title : people
        if item.kind == .song, parts.count > 1, !isCount(parts[1]) { item.album = parts[1] }
        return item
    }

    static func classify(_ item: inout MediaItem, endpoint: [String: Any]?) {
        guard let endpoint else { return }
        if let watch = dict(endpoint["watchEndpoint"]) {
            item.videoId = string(watch["videoId"])
            item.playlistId = string(watch["playlistId"])
            let type = string(dict(dict(watch["watchEndpointMusicSupportedConfigs"])?["watchEndpointMusicConfig"])?["musicVideoType"])
            item.kind = type == nil || type == "MUSIC_VIDEO_TYPE_ATV" ? .song : .video
        } else if let browse = dict(endpoint["browseEndpoint"]) {
            let browseId = string(browse["browseId"])
            item.browseId = browseId
            let page = string(dict(dict(browse["browseEndpointContextSupportedConfigs"])?["browseEndpointContextMusicConfig"])?["pageType"]) ?? ""
            if page.contains("ALBUM") {
                item.kind = .album
            } else if page.contains("PLAYLIST") {
                item.kind = .playlist
                if let browseId, browseId.hasPrefix("VL") { item.playlistId = String(browseId.dropFirst(2)) }
            } else if page.contains("ARTIST") || page.contains("USER_CHANNEL") {
                item.kind = .artist
            }
        } else if let list = dict(endpoint["watchPlaylistEndpoint"]) {
            item.kind = .playlist
            item.playlistId = string(list["playlistId"])
        }
    }

    static func queueItem(_ video: [String: Any]) -> MediaItem? {
        let title = text(video["title"])
        guard !title.isEmpty, let videoId = string(video["videoId"]) else { return nil }
        let watch = dict(dict(video["navigationEndpoint"])?["watchEndpoint"])
        let type = string(dict(dict(watch?["watchEndpointMusicSupportedConfigs"])?["watchEndpointMusicConfig"])?["musicVideoType"])
        let byline = text(video["longBylineText"]).components(separatedBy: " • ")
        let artist = text(video["shortBylineText"])
        let album = byline.count > 1 && !isCount(byline[1]) ? byline[1] : ""
        return MediaItem(
            kind: type == nil || type == "MUSIC_VIDEO_TYPE_ATV" ? .song : .video,
            title: title, subtitle: artist, artist: artist, album: album, thumbnail: thumbnail(video),
            videoId: videoId, playlistId: string(watch?["playlistId"]), duration: seconds(text(video["lengthText"])))
    }

    // MARK: Reading helpers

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

    static func shelfTitle(_ shelf: [String: Any]) -> String {
        let header = dict(shelf["header"])
        for key in ["musicCarouselShelfBasicHeaderRenderer", "musicImmersiveCarouselShelfBasicHeaderRenderer", "gridHeaderRenderer"] {
            let title = text(dict(header?[key])?["title"])
            if !title.isEmpty { return title }
        }
        return text(shelf["title"])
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
