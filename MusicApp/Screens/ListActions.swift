import MusicCore
import SwiftUI

/// The actions for songs picked in a list (a phone playlist's Edit, Select songs elsewhere):
/// play next, add to queue, start a radio, move to the top or bottom (a playlist in its own order), add to a
/// playlist, and the list's own removal; for YouTube Music's lists Download and like instead.
struct SongPickBar: View {
    let picked: [MediaItem]
    /// The list's name, for the queue.
    let name: String
    /// The playlist picked from, left out of Add to playlist.
    var playlistId: UUID?
    var removeLabel = ""
    /// Moves the picked songs to the top (true) or bottom; nil hides Move.
    var move: ((Bool) -> Void)?
    /// Leaves picking, with an ✕ at the start; nil where the page has its own Done.
    var done: (() -> Void)?
    /// Nil for a list that is not the phone's.
    var remove: (() -> Void)?
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music

    var body: some View {
        HStack(spacing: 18) {
            if let done {
                Button("Done selecting", systemImage: "xmark", action: done)
                    .labelStyle(.iconOnly).buttonStyle(.tap).foregroundStyle(.white)
            }
            Text(picked.isEmpty ? "Pick songs" : "\(picked.count) picked")
                .font(.subheadline.bold())
                // One line on narrow phones too, so the list below does not move at the first pick.
                .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 0)
            Group {
                QueueSongsButtons(songs: picked, name: name)
                if remove != nil {
                    Button("Start a radio from these", systemImage: "dot.radiowaves.left.and.right") {
                        music.startRadio(from: picked, name: picked.count == 1 ? "\(picked[0].title) radio" : "Radio from \(picked.count) songs")
                    }
                }
                if let move {
                    OptionsButton("Move \(MusicService.songs(picked.count))") {
                        Button("Move to top", systemImage: "arrow.up.to.line") { move(true) }
                        Button("Move to bottom", systemImage: "arrow.down.to.line") { move(false) }
                    } label: { Label("Move", systemImage: "arrow.up.arrow.down") }
                }
                OptionsButton("Add \(MusicService.songs(picked.count)) to") {
                    ForEach(library.library.orderedPlaylists.filter { $0.id != playlistId }) { other in
                        Button(other.name) {
                            let added = library.add(picked, toPlaylist: other.id)
                            library.notify("Added \(MusicService.songs(added)) to \(other.name)")
                        }
                    }
                } label: { Label("Add to playlist", systemImage: "text.badge.plus") }
                if let remove {
                    Button(removeLabel, systemImage: "trash", role: .destructive, action: remove)
                } else {
                    Button("Download", systemImage: "arrow.down.circle") {
                        music.download(picked)
                        library.notify("Downloading \(MusicService.songs(picked.count))")
                    }
                    Button("Save to liked songs", systemImage: "plus.circle") {
                        let added = library.like(picked)
                        library.notify(added == 0 ? "Already in your liked songs" : "Liked \(MusicService.songs(added))")
                    }
                }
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

/// Play or shuffle the songs by an artist played most here (an artist row's long press).
struct ArtistTopSongsButtons: View {
    let name: String
    let id: String?
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let songs = library.library.playable(library.library.listening(toArtist: name, id: id).songs.map(\.item)
            .filter { $0.videoId != nil })
        if !songs.isEmpty {
            Button("Play your top \(songs.count)", systemImage: "play.fill") {
                music.play(list: songs, startingAt: 0, name: "Your top songs: \(name)")
            }
            Button("Shuffle them", systemImage: "shuffle") { music.shuffle(list: songs, name: "Your top songs: \(name)") }
        }
    }
}

/// Saves a list of songs as a new phone playlist and says so.
struct SaveAsPlaylistButton: View {
    @Environment(LibraryStore.self) private var library
    let name: String
    let items: [MediaItem]

    var body: some View {
        Button("Save as playlist", systemImage: "text.badge.plus") {
            library.createPlaylist(named: name, items: items)
            library.notify("Saved \(MusicService.songs(items.count)) as \(name)")
        }
    }
}
