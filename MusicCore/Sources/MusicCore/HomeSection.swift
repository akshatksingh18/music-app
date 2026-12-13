import Foundation

/// Home's own sections, each of which Akshat can hide in Settings (Metrolist lets its most-played
/// playlists be hidden); stored as `HideableSection` describes.
public enum HomeSection: String, CaseIterable, HideableSection, Sendable {
    case jumpBackIn, speedDial, pickOfTheDay, listenLater, recentlyPlayed, yourWeek, yourMonth, madeForYou, newReleases, accountShelves, yourPlaylists

    public var title: String {
        switch self {
        case .jumpBackIn: "Jump back in"
        case .speedDial: "Speed dial"
        case .pickOfTheDay: "Pick of the day"
        case .listenLater: "Listen later"
        case .recentlyPlayed: "Recently played"
        case .yourWeek: "Your week"
        case .yourMonth: "Your month"
        case .madeForYou: "Made for you"
        case .newReleases: "New from artists you follow"
        case .accountShelves: "YouTube Music's shelves"
        case .yourPlaylists: "Your playlists"
        }
    }
}
