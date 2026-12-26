import MusicCore
import SwiftUI

/// The actions every song or list offers: rows of an `OptionSheet`, from its ⋯ or a long press.
struct ItemActions: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    @Environment(SongActions.self) private var actions

    var body: some View {
        if item.isTrack {
            Section {
                let liked = library.isLiked(item.videoId)
                Button(liked ? "Remove from liked songs" : "Save to liked songs", systemImage: liked ? "checkmark.circle.fill" : "plus.circle") {
                    if liked {
                        library.toggleLike(item)
                    } else {
                        library.saveToLikes(item)
                    }
                }
                Button("Add to playlist", systemImage: "text.badge.plus") {
                    actions.saving = item
                }
            }
            Section {
                queueButton(next: true)
                queueButton(next: false)
            }
            Section {
                download
                laterAndShare
            }
        }
        if item.kind != .artist {
            Button("Play", systemImage: "play.fill") { music.play(item) }
        }
        if item.isTrack {
            ForEach(library.library.bookmarks(of: item.videoId).prefix(3)) { bookmark in
                Button("Play from \(formatTime(bookmark.position))", systemImage: "bookmark") { music.play(bookmark: bookmark) }
            }
        }
        if !item.isTrack, item.kind != .artist {
            Button("Shuffle", systemImage: "shuffle") { music.shufflePlay(item) }
        }
        if item.isTrack, let albumId = item.albumId {
            Button("Go to album", systemImage: "square.stack") {
                screens.open(.collection(MediaItem(kind: .album, title: item.album, artist: item.artist, browseId: albumId)))
            }
        }
        if let artistId = item.artistId, item.kind != .artist {
            Button("Go to artist", systemImage: "person") {
                screens.open(.artist(MediaItem(kind: .artist, title: item.artist, artist: item.artist, browseId: artistId)))
            }
        } else if item.isTrack, !item.artist.isEmpty {
            Button("More by \(item.artist)", systemImage: "person") { screens.open(.artistSongs(item.artist)) }
        }
        if item.isTrack {
            let artist = LocalLibrary.mainArtist(of: item)
            let queuedByArtist = artist.isEmpty ? 0 : music.upNext.queued.filter {
                LocalLibrary.mainArtist(of: $0).caseInsensitiveCompare(artist) == .orderedSame
            }.count
            let queuedFromAlbum = music.upNext.queuedCount(fromAlbumOf: item)
            if queuedByArtist > 0 || queuedFromAlbum > 1 {
                OptionMenu("Remove from queue", systemImage: "text.badge.minus") {
                    if queuedByArtist > 0 {
                        Button("\(queuedByArtist) by \(artist)", systemImage: "person") { music.removeQueued(byArtist: artist) }
                    }
                    if queuedFromAlbum > 1 {
                        Button("\(queuedFromAlbum) from \(item.album.isEmpty ? "its album" : item.album)",
                               systemImage: "square.stack.3d.down.forward") { music.removeQueued(fromAlbumOf: item) }
                    }
                }
            }
            Button("Start radio", systemImage: "dot.radiowaves.left.and.right") { music.startRadio(item) }
            if item.videoId != nil {
                let inDial = library.library.isInDial(item.videoId)
                Button(inDial ? "Remove from Speed dial" : "Keep in Speed dial", systemImage: inDial ? "pin.slash" : "pin") {
                    library.toggleDial(item)
                }
                if music.player.canStream {
                    Button("Song credits", systemImage: "person.text.rectangle") { actions.credits = item }
                }
            }
            let hidden = library.isHidden(item.videoId)
            if !hidden, item.videoId != nil, !library.library.isUnsuggested(item.videoId), music.player.canStream {
                Button("Grow Discover from this", systemImage: "sparkles") {
                    Task { await music.loadDiscover(fresh: true, from: item) }
                }
            }
            // Rarely used: hiding, snoozing, suggestions and private plays, one submenu deep.
            OptionMenu("Hide or snooze", systemImage: "hand.raised") {
                Button(hidden ? "Unhide this song" : "Never play this song", systemImage: hidden ? "eye" : "eye.slash") {
                    library.toggleHidden(item)
                    // Hiding the song playing skips it at once.
                    if !hidden, item.videoId == music.player.state.videoId { music.player.control(.next) }
                }
                if !hidden {
                    let snoozed = library.library.isSnoozed(item.videoId)
                    Button(snoozed ? "Unsnooze" : "Snooze for 30 days", systemImage: snoozed ? "moon.zzz.fill" : "moon.zzz") {
                        if snoozed { library.unsnooze(item.videoId) } else { library.snooze(item) }
                        if !snoozed, item.videoId == music.player.state.videoId { music.player.control(.next) }
                    }
                }
                if !hidden, item.videoId != nil {
                    let unsuggested = library.library.isUnsuggested(item.videoId)
                    Button(unsuggested ? "Suggest this song again" : "Don't suggest this song",
                           systemImage: unsuggested ? "hand.thumbsup" : "hand.thumbsdown") { music.toggleDontSuggest(item) }
                    let kept = library.library.isPrivateSong(item.videoId)
                    Button(kept ? "Count its plays again" : "Keep its plays private",
                           systemImage: kept ? "eye" : "eye.slash.circle") { library.togglePrivateSong(item) }
                }
                hideArtistButton
            }
        } else if item.kind == .album || item.kind == .playlist {
            ListActions(item: item)
            Button("Download", systemImage: "arrow.down.circle") { music.download(item) }
        } else if item.kind == .artist {
            hideArtistButton
        }
        if !item.isTrack, item.browseId != nil {
            PinButton(item: item)
        }
        if !item.isTrack { laterAndShare }
    }

    private func queueButton(next: Bool) -> some View {
        Button {
            if next { music.playNext(item) } else { music.addToQueue(item) }
        } label: {
            Label {
                VStack(alignment: .leading) {
                    Text(next ? "Play next" : "Add to queue")
                    Text(next ? "First in your queue" : "After your other additions")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: next ? "text.line.first.and.arrowtriangle.forward" : "text.append") }
        }
    }

    @ViewBuilder private var download: some View {
        if let videoId = item.videoId {
            if music.player.downloads.contains(videoId) {
                Button("Remove download", systemImage: "arrow.down.circle.dotted", role: .destructive) {
                    music.removeDownloads([item])
                }
            } else if music.player.downloader.isQueued(videoId) {
                Button("Cancel download", systemImage: "stop.circle") { music.player.downloader.cancel(videoId) }
            } else {
                Button("Download", systemImage: "arrow.down.circle") { music.download(item) }
            }
        }
    }

    @ViewBuilder private var laterAndShare: some View {
        if item.kind != .artist, !item.isTrack || item.videoId != nil {
            let later = library.library.isLater(item)
            Button(later ? "Remove from Listen later" : "Listen later",
                   systemImage: later ? "clock.badge.xmark" : "clock") { library.toggleLater(item) }
        }
        Button("Share as picture", systemImage: "photo") { screens.open(.songCard(item)) }
        if let link = item.shareLink {
            ShareLink(item: link) { Label("Share", systemImage: "square.and.arrow.up") }.optionShare()
            Button("QR code", systemImage: "qrcode") { screens.open(.qrCode(item)) }
        }
    }

    /// Don't play this artist (the song's first credited artist, or the artist itself), and, while
    /// it is not hidden, Don't suggest it.
    @ViewBuilder
    private var hideArtistButton: some View {
        let name = LocalLibrary.mainArtist(of: item)
        let id = item.kind == .artist ? item.browseId : item.artistId
        if !name.isEmpty {
            let hidden = library.isArtistHidden(name, id: id)
            Button(hidden ? "Play \(name) again" : "Don't play \(name)", systemImage: hidden ? "person" : "person.slash") {
                library.toggleHiddenArtist(name, id: id, thumbnail: item.kind == .artist ? item.thumbnail : nil)
                // Hiding the artist playing skips the song at once.
                if !hidden, let state = music.player.state.item, library.isBlocked(state) { music.player.control(.next) }
            }
            if !hidden {
                let unsuggested = library.library.isArtistUnsuggested(name: name, id: id)
                Button(unsuggested ? "Suggest \(name) again" : "Don't suggest \(name)",
                       systemImage: unsuggested ? "hand.thumbsup" : "hand.thumbsdown") {
                    music.toggleDontSuggestArtist(name, id: id, thumbnail: item.kind == .artist ? item.thumbnail : nil)
                }
            }
        }
    }
}


/// A whole album's or playlist's songs: into the queue, into a playlist, or liked.
private struct ListActions: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.queue(item, next: true) }
        Button("Add to queue", systemImage: "text.append") { music.queue(item, next: false) }
        OptionMenu("Add songs to playlist", systemImage: "text.badge.plus") {
            Button("New playlist", systemImage: "plus") { music.addSongs(of: item, toPlaylist: nil) }
            ForEach(library.library.orderedPlaylists.filter { LocalLibrary.phoneListId($0.id) != item.browseId }) { playlist in
                Button(playlist.name) { music.addSongs(of: item, toPlaylist: playlist.id) }
            }
        }
        if item.browseId != LocalLibrary.likedListId {
            Button("Like all songs", systemImage: "heart") { music.likeSongs(of: item) }
        }
    }
}
