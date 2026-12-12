import MusicCore
import SwiftUI

/// The actions for songs picked in a list (a phone playlist's Edit, Liked songs' Select):
/// play next, add to queue, add to a playlist, and the list's own removal.
struct SongPickBar: View {
    let picked: [MediaItem]
    /// The list's name, for the queue.
    let name: String
    /// The playlist picked from, left out of Add to playlist.
    var playlistId: UUID?
    let removeLabel: String
    let remove: () -> Void
    @Environment(LibraryStore.self) private var library

    var body: some View {
        HStack(spacing: 18) {
            Text(picked.isEmpty ? "Pick songs" : "\(picked.count) picked")
                .font(.subheadline.bold())
            Spacer()
            Group {
                QueueSongsButtons(songs: picked, name: name)
                Menu("Add to playlist", systemImage: "text.badge.plus") {
                    ForEach(library.library.orderedPlaylists.filter { $0.id != playlistId }) { other in
                        Button(other.name) {
                            let added = library.add(picked, toPlaylist: other.id)
                            library.notify("Added \(MusicService.songs(added)) to \(other.name)")
                        }
                    }
                }
                Button(removeLabel, systemImage: "trash", role: .destructive, action: remove)
            }
            .labelStyle(.iconOnly)
            .disabled(picked.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// Play next and Add to queue for several songs (picked songs, a mix card's long press).
struct QueueSongsButtons: View {
    let songs: [MediaItem]
    /// The list's name, for the queue.
    let name: String
    @Environment(MusicService.self) private var music

    var body: some View {
        Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
            music.queue(songs: songs, name: name, next: true)
        }
        Button("Add to queue", systemImage: "text.append") {
            music.queue(songs: songs, name: name, next: false)
        }
    }
}
