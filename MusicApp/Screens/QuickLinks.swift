import MusicCore
import SwiftUI

private extension ListeningShortcut {
    var icon: String {
        switch self {
        case .downloads, .offline: "arrow.down.circle"
        case .bookmarks: "bookmark"
        case .stats: "chart.bar"
        case .later: "clock"
        case .lyrics: "quote.bubble"
        case .backup: "icloud"
        case .privacy: "lock"
        }
    }

    @MainActor
    func open(in screens: AppScreens) {
        switch self {
        case .downloads: screens.open(.downloads)
        case .bookmarks: screens.open(.bookmarks)
        case .stats: screens.open(.stats)
        case .later: screens.open(.later)
        case .lyrics: screens.settingsRequest = SettingsRequest(query: "lyrics")
        case .backup: screens.settingsRequest = SettingsRequest(query: "backup")
        case .privacy, .offline: screens.settingsRequest = SettingsRequest(query: rawValue)
        }
    }
}

struct SearchQuickLink: View {
    let shortcut: ListeningShortcut
    let dismissKeyboard: () -> Void
    @Environment(AppScreens.self) private var screens

    var body: some View {
        Button {
            dismissKeyboard()
            shortcut.open(in: screens)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: shortcut.icon).foregroundStyle(Color.appAccent)
                Text(shortcut.rawValue).font(.subheadline.bold())
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
        .padding(.top, 12)
        .accessibilityHint("Opens this shortcut and keeps your search")
    }
}

struct LibraryQuickLinks: View {
    let hidden: Set<LibraryShortcut>
    @Environment(AppScreens.self) private var screens
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if !hidden.isSuperset(of: [.downloads, .bookmarks, .stats]) {
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            layout {
                if !hidden.contains(.downloads) { tile(.downloads, hue: 168) }
                if !hidden.contains(.bookmarks) { tile(.bookmarks, hue: 24) }
                if !hidden.contains(.stats) { tile(.stats, hue: 322) }
            }
            .padding(.bottom, 12)
        }
    }

    private func tile(_ shortcut: ListeningShortcut, hue: Double) -> some View {
        Button { shortcut.open(in: screens) } label: {
            VStack(alignment: .leading, spacing: 6) {
                // One height for every icon, so the names line up.
                Image(systemName: shortcut.icon).font(.system(size: 20, weight: .semibold)).frame(height: 24)
                Spacer(minLength: 0)
                Text(shortcut.rawValue).font(.footnote.bold())
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .leading)
            .background { TilePaint(hue: hue) }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
