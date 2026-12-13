import Foundation

/// Home's own sections, each of which Akshat can hide in Settings (Metrolist lets its most-played
/// playlists be hidden); stored as `HideableSection` describes.
public enum HomeSection: String, CaseIterable, HideableSection, Sendable {
    case jumpBackIn, listenLater, recentlyPlayed, yourWeek, madeForYou, newReleases, accountShelves, yourPlaylists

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
}
