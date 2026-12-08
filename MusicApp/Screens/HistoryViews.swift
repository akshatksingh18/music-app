import MusicCore
import SwiftUI

/// History: every song played in the last 90 days, newest first. Swipe left to remove a play;
/// the menu clears it all or starts a private session. Hidden (Akshat found it repeats Home's
/// Recently played): nothing opens it now; plays are still recorded for stats and mixes, and
/// Settings → Your library clears them.
struct HistoryView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var confirmingClear = false

    var body: some View {
        let plays = library.library.history
        let items = plays.map(\.item)
        List {
            if music.isPrivate {
                PrivateSessionBanner().listRowSeparator(.hidden)
            }
            ForEach(Array(plays.enumerated()), id: \.offset) { index, play in
                ItemRow(item: play.item) { music.play(list: items, startingAt: index, name: "History") }
                    .queueSwipes(play.item, music)
            }
            .onDelete { library.removePlays(at: $0) }
        }
        .listStyle(.plain)
        .overlay { if plays.isEmpty { Text("Nothing played yet.").foregroundStyle(.secondary) } }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis.circle") {
                    Button(music.isPrivate ? "End private session" : "Start private session",
                           systemImage: music.isPrivate ? "eye" : "eye.slash") {
                        music.setPrivate(!music.isPrivate)
                    }
                    Button("Clear history", systemImage: "trash", role: .destructive) { confirmingClear = true }
                        .disabled(plays.isEmpty)
                }
            }
        }
        .confirmationDialog("Clear all \(plays.count) plays?", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { library.clearHistory() }
        } message: {
            Text("Stats, Recently played and the mixes start again from nothing. Likes and playlists stay. A library backup can bring the history back.")
        }
    }
}

/// Shown while a private session is on, with a button to end it.
struct PrivateSessionBanner: View {
    @Environment(MusicService.self) private var music

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "eye.slash").foregroundStyle(Color.appAccent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Private session").font(.subheadline.bold())
                Text("Songs you play now stay out of history, stats and mixes.").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("End") { music.setPrivate(false) }.font(.subheadline)
        }
        .padding(12)
        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Songs Akshat never wants to hear: skipped when they start, left out of lists. Swipe to unhide.
struct HiddenSongsView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let hidden = library.library.hidden
        List {
            ForEach(hidden) { item in
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 44, corner: 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1)
                        Text(item.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .swipeActions {
                    Button("Unhide", systemImage: "eye") { library.toggleHidden(item) }.tint(Color.appAccent)
                }
                .contextMenu {
                    Button("Unhide", systemImage: "eye") { library.toggleHidden(item) }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if hidden.isEmpty {
                Text("Songs you choose Never play this song for appear here.").foregroundStyle(.secondary).padding()
            }
        }
        .navigationTitle("Hidden songs")
    }
}
