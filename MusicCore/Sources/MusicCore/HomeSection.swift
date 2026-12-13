import Foundation

/// Home's own sections, each of which Akshat can hide in Settings (Metrolist lets its most-played
/// playlists be hidden). Kept as a comma-separated list of the hidden ones' raw values.
public enum HomeSection: String, CaseIterable, Sendable, Identifiable {
    case jumpBackIn, listenLater, recentlyPlayed, yourWeek, madeForYou, newReleases, accountShelves, yourPlaylists

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .jumpBackIn: "Jump back in"
        case .listenLater: "Listen later"
        case .recentlyPlayed: "Recently played"
        case .yourWeek: "Your week"
        case .madeForYou: "Made for you"
        case .newReleases: "New from artists you follow"
        case .accountShelves: "YouTube Music's shelves"
        case .yourPlaylists: "Your playlists"
        }
    }

    /// The hidden sections in a stored list; unknown names (from a later version) are ignored.
    public static func hidden(in stored: String) -> Set<HomeSection> {
        Set(stored.split(separator: ",").compactMap { HomeSection(rawValue: String($0)) })
    }

    /// The stored list with `section` shown or hidden, in the sections' own order.
    public static func storing(_ section: HomeSection, shown: Bool, in stored: String) -> String {
        var hidden = hidden(in: stored)
        if shown { hidden.remove(section) } else { hidden.insert(section) }
        return allCases.filter(hidden.contains).map(\.rawValue).joined(separator: ",")
    }
}
