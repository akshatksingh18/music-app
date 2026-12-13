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

    /// Every section in a stored order (Deezer's layout choice): the listed ones first, once each,
    /// then any not listed (new in a later version) in their own order.
    public static func ordered(in stored: String) -> [Self] {
        var seen = Set<Self>()
        let listed = stored.split(separator: ",").compactMap { Self(rawValue: String($0)) }.filter { seen.insert($0).inserted }
        return listed + allCases.filter { !seen.contains($0) }
    }

    /// The stored order for `order`; empty when it is the sections' own.
    public static func storing(order: [Self]) -> String {
        order == ordered(in: "") ? "" : order.map(\.rawValue).joined(separator: ",")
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
