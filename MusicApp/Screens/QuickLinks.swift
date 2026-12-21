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
            let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            layout {
                if !hidden.contains(.downloads) { tile(.downloads) }
                if !hidden.contains(.bookmarks) { tile(.bookmarks) }
                if !hidden.contains(.stats) { tile(.stats) }
            }
            .padding(.bottom, 10)
        }
    }

    private func tile(_ shortcut: ListeningShortcut) -> some View {
        Button { shortcut.open(in: screens) } label: {
            VStack(spacing: 5) {
                Image(systemName: shortcut.icon)
                Text(shortcut.rawValue).font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}
