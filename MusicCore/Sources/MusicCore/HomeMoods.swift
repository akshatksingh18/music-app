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

    public init(shelves: [Shelf], chips: [HomeChip]) {
        self.shelves = shelves
        self.chips = chips
    }
}

extension CatalogParser {
    /// Home's shelves and mood chips from a `browse` answer for `FEmusic_home`.
    public static func homeFeed(in root: Any) -> HomeFeed {
        HomeFeed(shelves: shelves(in: root), chips: homeChips(in: root))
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
