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

/// A pasted YouTube or YouTube Music link: its song to play, or a button to its page.
struct SearchLinkRow: View {
    let link: MusicLink
    let dismissKeyboard: () -> Void
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @State private var item: MediaItem?
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader("From your link")
            if case .list(let page) = link {
                Button {
                    dismissKeyboard()
                    screens.openOrPlay(page, music)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "link").foregroundStyle(Color.appAccent)
                        Text("Open this \(page.title.lowercased())").font(.subheadline.bold())
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(Color.surface, in: RoundedRectangle(cornerRadius: 9))
                }
                .buttonStyle(.tap)
            } else if let item {
                ItemRow(item: item, showsDuration: true) {
                    dismissKeyboard()
                    library.recordFound(item)
                    music.play(item)
                }
            } else if let problem {
                LoadProblem(message: problem) { Task { await load() } }
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
            }
        }
        .task(id: link) { await load() }
    }

    private func load() async {
        item = nil
        problem = nil
        guard case .song(let videoId) = link else { return }
        do {
            let found = try await music.song(videoId)
            guard !Task.isCancelled else { return }
            item = found
            if found == nil { problem = "YouTube Music has no song at this link." }
        } catch {
            guard !Task.isCancelled else { return }
            problem = "The link did not load: \(PlayerController.describe(error))"
        }
    }
}
