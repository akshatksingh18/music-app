import Foundation

/// One of YouTube Music's radio tunings, the chips over a radio's queue (All, Popular, Discover,
/// Deep cuts, moods and genres): the same radio's list with that leaning.
public struct RadioTuning: Hashable, Sendable, Identifiable {
    public var title: String
    public var playlistId: String
    public var params: String?
    public var isSelected: Bool

    public init(title: String, playlistId: String, params: String? = nil, isSelected: Bool = false) {
        self.title = title
        self.playlistId = playlistId
        self.params = params
        self.isSelected = isSelected
    }

    public var id: String { title }
}

extension CatalogParser {
    /// The radio's tunings in a `next` response: chips whose action refills the queue from a
    /// watch endpoint. Other chips (none expected in `next`) are left out.
    public static func radioTunings(in root: Any) -> [RadioTuning] {
        var found: [RadioTuning] = []
        walk(root) { key, chip in
            guard key == "chipCloudChipRenderer" else { return false }
            let update = dict(dict(chip["navigationEndpoint"])?["queueUpdateCommand"])
            let watch = dict(dict(update?["fetchContentsCommand"])?["watchEndpoint"])
            let title = text(chip["text"])
            if let watch, let list = string(watch["playlistId"]), !title.isEmpty, !found.contains(where: { $0.title == title }) {
                found.append(RadioTuning(title: title, playlistId: list, params: string(watch["params"]),
                                         isSelected: bool(chip["isSelected"]) ?? false))
            }
            return true
        }
        return found
    }
}
