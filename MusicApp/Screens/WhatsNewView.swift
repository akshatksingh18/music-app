import MusicCore
import SwiftUI

/// What's new, from the side drawer (Spotify's): albums and singles by the artists followed, the
/// ones out since the page was last open first.
struct WhatsNewView: View {
    /// The releases shown here before, one ID to a line.
    static let seenKey = "seenReleases"

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @AppStorage(WhatsNewView.seenKey) private var seen = ""
    /// Kept while the page is open, though its releases count as seen at once.
    @State private var fresh: [MediaItem] = []
    @State private var loading = true

    var body: some View {
        let releases = music.releases
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text("Albums and singles by the artists you follow.").font(.subheadline).foregroundStyle(.secondary)
                    .padding(.top, 4).padding(.bottom, 8)
                if !releases.isEmpty {
                    if !fresh.isEmpty {
                        SectionHeader("New")
                        rows(fresh)
                        SectionHeader("Earlier")
                    }
                    rows(releases.filter { !fresh.contains($0) })
                } else if library.library.followed.isEmpty {
                    Text("Follow an artist from their page, and their new music shows here.")
                        .foregroundStyle(.secondary).padding(.vertical, 30)
                } else if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 80)
                } else if music.releasesFor != nil {
                    Text("Nothing new from them lately.").foregroundStyle(.secondary).padding(.vertical, 30)
                } else {
                    LoadProblem(message: player.canStream ? "New music did not load." : "New music needs a connection.") {
                        Task { await load(force: true) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .refreshable { await load(force: true) }
        .task { await load() }
        .navigationTitle("What's new")
    }

    private func rows(_ items: [MediaItem]) -> some View {
        ForEach(items) { item in
            ItemRow(item: item) { screens.openOrPlay(item, music) }
        }
    }

    private func load(force: Bool = false) async {
        loading = true
        if player.canStream { await music.loadReleases(force: force) }
        loading = false
        let unseen = Releases.unseen(music.releases, seen: seen.lines)
        if !unseen.isEmpty { fresh = unseen }
        seen = Releases.seen(music.releases, before: seen.lines).joined(separator: "\n")
    }
}

extension String {
    var lines: [String] { split(separator: "\n").map(String.init) }
}
