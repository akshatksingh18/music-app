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
        case .lyrics: screens.openSettings("lyrics")
        case .backup: screens.openSettings("backup")
        case .privacy, .offline: screens.openSettings(rawValue)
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
        .buttonStyle(.tap)
        .padding(.top, 12)
        .accessibilityHint("Opens this shortcut and keeps your search")
    }
}
