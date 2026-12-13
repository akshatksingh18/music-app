import Foundation

/// Sections Akshat can hide in Settings (Home's sections, Library's rows), kept as a
/// comma-separated list of the hidden ones' raw values.
public protocol HideableSection: CaseIterable, Hashable, Identifiable, RawRepresentable where RawValue == String {
    var title: String { get }
}

extension HideableSection {
    public var id: String { rawValue }

    /// The hidden sections in a stored list; unknown names (from a later version) are ignored.
    public static func hidden(in stored: String) -> Set<Self> {
        Set(stored.split(separator: ",").compactMap { Self(rawValue: String($0)) })
    }

    /// The stored list with `section` shown or hidden, in the sections' own order.
    public static func storing(_ section: Self, shown: Bool, in stored: String) -> String {
        var hidden = hidden(in: stored)
        if shown { hidden.remove(section) } else { hidden.insert(section) }
        return allCases.filter { hidden.contains($0) }.map(\.rawValue).joined(separator: ",")
    }
}

/// Library's shortcut rows Settings → Library can hide (Doppler's and Apple Music's library
/// customization). Liked songs, playlists and Hidden always show.
public enum LibraryShortcut: String, CaseIterable, HideableSection, Sendable {
    case downloads, stats, listenLater, bookmarks

    public var title: String {
        switch self {
        case .downloads: "Downloads"
        case .stats: "Your stats"
        case .listenLater: "Listen later"
        case .bookmarks: "Bookmarks"
        }
    }
}
