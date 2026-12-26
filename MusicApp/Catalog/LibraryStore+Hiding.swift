import Foundation
import MusicCore

/// Keeping songs and artists out: hiding, not suggesting, snoozing, private plays, Listen later and
/// Speed dial's kept songs.
extension LibraryStore {
    func isHidden(_ videoId: String?) -> Bool { library.isHidden(videoId) }

    func toggleHidden(_ item: MediaItem) {
        if update({ $0.toggleHidden(item) }), let videoId = item.videoId {
            offerUndo(.hid(videoId), "Won't play \(item.title)")
        }
    }

    /// Don't suggest: marks or unmarks a song (it still plays when chosen), with Undo on marking.
    func toggleUnsuggested(_ item: MediaItem) {
        let marked = update { $0.toggleUnsuggested(item) }
        if marked {
            notify("Won't suggest \(item.title)") { [weak self] in self?.toggleUnsuggested(item) }
        }
    }

    /// Keep plays private for one song, with Undo on marking.
    func togglePrivateSong(_ item: MediaItem) {
        let marked = update { $0.togglePrivateSong(item) }
        if marked {
            notify("Plays of \(item.title) stay private") { [weak self] in self?.togglePrivateSong(item) }
        }
    }

    /// Skips a song for 30 days; notes when it plays again.
    func snooze(_ item: MediaItem) {
        guard let until = update({ $0.snooze(item, now: Date()) }), let videoId = item.videoId else { return }
        offerUndo(.snoozed(videoId), "Snoozed until \(until.formatted(.dateTime.day().month()))")
    }

    func unsnooze(_ videoId: String?) {
        update { $0.unsnooze(videoId) }
    }

    /// Hidden by song or by artist.
    func isBlocked(_ item: MediaItem) -> Bool { library.isBlocked(item) }

    func isArtistHidden(_ name: String, id: String?) -> Bool { library.isArtistHidden(name: name, id: id) }

    func toggleHiddenArtist(_ name: String, id: String?, thumbnail: URL? = nil) {
        update { $0.toggleHiddenArtist(name: name, id: id, thumbnail: thumbnail) }
    }

    /// Adds to Listen later or takes out, saying which.
    func toggleLater(_ item: MediaItem) {
        let added = update { $0.toggleLater(item) }
        notify(added ? "Added \(item.title) to Listen later" : "Removed \(item.title) from Listen later")
    }

    /// Keeps a song in Home's Speed dial or lets it go, saying which.
    func toggleDial(_ item: MediaItem) {
        let kept = library.isInDial(item.videoId)
        guard update({ $0.toggleDial(item) }) else {
            return notify("Speed dial already keeps \(LocalLibrary.dialLimit) songs. Remove one first.")
        }
        notify(kept ? "Speed dial no longer keeps \(item.title)" : "Kept \(item.title) in Speed dial")
    }

    func moveDial(from source: IndexSet, to destination: Int) {
        update { $0.moveDial(from: source, to: destination) }
    }

    func removeDial(at offsets: IndexSet) {
        update { $0.removeDial(at: offsets) }
    }

    func toggleUnsuggestedArtist(_ name: String, id: String?, thumbnail: URL? = nil) {
        update { $0.toggleUnsuggestedArtist(name: name, id: id, thumbnail: thumbnail) }
    }
}
