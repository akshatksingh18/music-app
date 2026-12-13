import MusicCore
import SwiftUI

/// Library → Recently deleted: phone playlists deleted in the last 30 days, each with Restore
/// (Spotify's Recover playlists); swipe deletes one for good.
struct RecentlyDeletedView: View {
    @Environment(LibraryStore.self) private var library
    @State private var forgetting: DeletedPlaylist?

    var body: some View {
        let now = Date()
        let entries = library.library.recentlyDeleted(now: now)
        List {
            Section {
                ForEach(entries) { entry in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.playlist.name).lineLimit(1)
                            Text(Self.detail(entry, now: now)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Button("Restore") { library.restoreDeleted(entry) }
                            .buttonStyle(.bordered)
                            .tint(Color.appAccent)
                            .accessibilityLabel("Restore \(entry.playlist.name)")
                    }
                    .swipeActions {
                        Button("Delete now", systemImage: "trash", role: .destructive) { forgetting = entry }
                    }
                }
            } footer: {
                if !entries.isEmpty {
                    Text("Deleted phone playlists stay here for 30 days, then go for good. Restore puts one back with its songs, cover, notes and folder.")
                }
            }
        }
        .overlay {
            if entries.isEmpty {
                ContentUnavailableView("Nothing deleted lately", systemImage: "trash",
                                       description: Text("Deleted phone playlists stay here for 30 days."))
            }
        }
        .navigationTitle("Recently deleted")
        .confirmationDialog(
            "Delete for good?", isPresented: Binding(get: { forgetting != nil }, set: { if !$0 { forgetting = nil } }),
            titleVisibility: .visible, presenting: forgetting
        ) { entry in
            Button("Delete \(entry.playlist.name)", role: .destructive) { library.forgetDeleted(entry.id) }
        } message: { _ in
            Text("Only a library backup can bring it back after this.")
        }
    }

    /// "12 songs · deleted 3 days ago · 27 days left".
    private static func detail(_ entry: DeletedPlaylist, now: Date) -> String {
        let when = entry.deleted.formatted(.relative(presentation: .named))
        let left = entry.daysLeft(now: now)
        return "\(MusicService.songs(entry.playlist.items.count)) · deleted \(when) · \(left) day\(left == 1 ? "" : "s") left"
    }
}
