import Foundation

/// One of the mood chips over YouTube Music's Home (Relax, Energize, Workout…): Home again,
/// filtered to that mood.
public struct HomeChip: Hashable, Sendable, Identifiable {
    public var title: String
    public var params: String

    public init(title: String, params: String) {
        self.title = title
        self.params = params
    }

    public var id: String { params }
}

/// Home's shelves and the mood chips over them.
public struct HomeFeed: Sendable {
    public var shelves: [Shelf]
    public var chips: [HomeChip]
    /// The token for the shelves after these: Home comes about three shelves at a time.
    public var continuation: String?

    public init(shelves: [Shelf], chips: [HomeChip], continuation: String? = nil) {
        self.shelves = shelves
        self.chips = chips
        self.continuation = continuation
    }

    /// These shelves and then the new ones, without any already there.
    public static func joined(_ shelves: [Shelf], _ more: [Shelf]) -> [Shelf] {
        var seen = Set(shelves.map(\.id))
        return shelves + more.filter { seen.insert($0.id).inserted }
    }
}

extension CatalogParser {
    /// Home's shelves and mood chips from a `browse` answer for `FEmusic_home`, or its further
    /// shelves from an answer asked for with a continuation token.
    public static func homeFeed(in root: Any) -> HomeFeed {
        HomeFeed(shelves: shelves(in: root), chips: homeChips(in: root), continuation: homeContinuation(in: root))
    }

    /// The token after the page's list of shelves (never one inside a shelf, which is for its songs).
    static func homeContinuation(in root: Any) -> String? {
        var token: String?
        walk(root) { key, value in
            switch key {
            case "sectionListRenderer", "sectionListContinuation":
                token = token ?? trackContinuation(shelf: value)
            case "appendContinuationItemsAction":
                token = token ?? continuationToken(in: array(value["continuationItems"]) ?? [])
            default: return false
            }
            return true
        }
        return token
    }

    /// The chips that browse Home again with a filter; others (sign-in, other pages) are left out.
    public static func homeChips(in root: Any) -> [HomeChip] {
        var found: [HomeChip] = []
        walk(root) { key, chip in
            guard key == "chipCloudChipRenderer" else { return false }
            let browse = dict(dict(chip["navigationEndpoint"])?["browseEndpoint"])
            let title = text(chip["text"])
            if string(browse?["browseId"]) == "FEmusic_home", let params = string(browse?["params"]), !params.isEmpty,
               !title.isEmpty, !found.contains(where: { $0.params == params }) {
                found.append(HomeChip(title: title, params: params))
            }
            return true
        }
        return found
    }
}
