import MusicCore
import SwiftUI

/// Listening history, from the side drawer: every song played in the last 90 days by day (as
/// Spotify), newest first. Swipe left to remove a play; the menu clears it all or starts a private
/// session.
struct HistoryView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var confirmingClear = false
    @State private var find = ""

    var body: some View {
        let plays = library.library.history
        let items = plays.map(\.item)
        let days = HistoryDay.days(of: plays, find: find)
        List {
            PageRows {
                if plays.count >= 15 {
                    FindField(prompt: "Find in history", text: $find).padding(.top, 4)
                    if days.isEmpty { Text("No songs match.").foregroundStyle(.secondary).padding(.vertical, 20) }
                }
                if music.isPrivate {
                    PrivateSessionBanner().listRowSeparator(.hidden)
                }
                ForEach(days) { day in
                    Text(name(of: day.id)).font(.title3.bold())
                        .padding(.top, 20).padding(.bottom, 4)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(day.entries) { entry in
                        ItemRow(item: entry.play.item) { music.play(list: items, startingAt: entry.id, name: "History") }
                            .queueSwipes(entry.play.item, music)
                    }
                    .onDelete { places in library.removePlays(at: IndexSet(places.map { day.entries[$0].id })) }
                }
            }
        }
        .listStyle(.plain)
        .overlay { if plays.isEmpty { Text("Nothing played yet.").foregroundStyle(.secondary) } }
        .navigationTitle("History")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                OptionsButton("History") {
                    Button(music.isPrivate ? "End private session" : "Start private session",
                           systemImage: music.isPrivate ? "eye" : "eye.slash") {
                        music.setPrivate(!music.isPrivate)
                    }
                    Button("Clear history", systemImage: "trash", role: .destructive) { confirmingClear = true }
                        .disabled(plays.isEmpty)
                } label: { Image(systemName: "ellipsis") }
                .accessibilityLabel("More")
                .tint(.white)
            }
        }
        .confirmationDialog("Clear all \(plays.count) plays" + (library.library.months.isEmpty ? "?" : " and past months?"), isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("Clear history", role: .destructive) { library.clearHistory() }
        } message: {
            Text("Stats, Recently played and the mixes start again from nothing. Likes and playlists stay. A library backup can bring the history back.")
        }
    }

    /// "Today", "Yesterday", "Thursday 24 December".
    private func name(of day: Date) -> String {
        if Calendar.current.isDateInToday(day) { return "Today" }
        if Calendar.current.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).day().month(.wide))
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

/// Songs and artists Akshat never wants to hear: skipped when they start, left out of lists.
/// Swipe to unhide.
struct HiddenSongsView: View {
    @Environment(LibraryStore.self) private var library

    /// Takes an artist off Don't suggest (its row's swipe and long press).
    private func suggestAgain(_ artist: MediaItem) -> some View {
        Button("Suggest again", systemImage: "hand.thumbsup") {
            library.toggleUnsuggestedArtist(artist.title, id: artist.browseId)
        }
    }

    var body: some View {
        let hidden = library.library.hidden
        let artists = library.library.hiddenArtists
        let snoozed = library.library.snoozed.filter { $0.until > Date() }
        let unsuggested = library.library.unsuggested
        let quietArtists = library.library.unsuggestedArtists
        let privateSongs = library.library.privateSongs
        List {
            PageRows {
                if !snoozed.isEmpty {
                    Section("Snoozed") {
                        ForEach(snoozed) { entry in
                            HStack(spacing: 12) {
                                Artwork(url: entry.item.thumbnail, size: 44, corner: 5)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.item.title).lineLimit(1)
                                    Text("Back \(entry.until.formatted(.dateTime.day().month()))").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                            .swipeActions {
                                Button("Unsnooze", systemImage: "moon.zzz") { library.unsnooze(entry.item.videoId) }.tint(Color.appAccent)
                            }
                            .holdOptions(OptionHead(entry.item)) {
                                Button("Unsnooze", systemImage: "moon.zzz") { library.unsnooze(entry.item.videoId) }
                            }
                        }
                    }
                }
                if !artists.isEmpty {
                    Section("Artists") {
                        ForEach(artists) { artist in
                            HStack(spacing: 12) {
                                Artwork(url: artist.thumbnail, size: 44, circle: true)
                                Text(artist.title).lineLimit(1)
                            }
                            .swipeActions {
                                Button("Unhide", systemImage: "eye") { library.toggleHiddenArtist(artist.title, id: artist.browseId) }
                                    .tint(Color.appAccent)
                            }
                            .holdOptions(OptionHead(artist)) {
                                Button("Unhide", systemImage: "eye") { library.toggleHiddenArtist(artist.title, id: artist.browseId) }
                            }
                        }
                    }
                }
                Section {
                    ForEach(hidden) { item in
                        HiddenSongRow(item: item, action: "Unhide", icon: "eye") { library.toggleHidden(item) }
                    }
                } header: {
                    if !hidden.isEmpty, !artists.isEmpty || !snoozed.isEmpty || !unsuggested.isEmpty || !quietArtists.isEmpty || !privateSongs.isEmpty { Text("Songs") }
                }
                if !unsuggested.isEmpty {
                    Section {
                        ForEach(unsuggested) { item in
                            HiddenSongRow(item: item, action: "Suggest again", icon: "hand.thumbsup") { library.toggleUnsuggested(item) }
                        }
                    } header: {
                        Text("Not suggested")
                    } footer: {
                        Text("Left out of Discover, Suggested songs and Smart shuffle; they still play when you choose them.")
                    }
                }
                if !quietArtists.isEmpty {
                    Section {
                        ForEach(quietArtists) { artist in
                            HStack(spacing: 12) {
                                Artwork(url: artist.thumbnail, size: 44, circle: true)
                                Text(artist.title).lineLimit(1)
                            }
                            .swipeActions { suggestAgain(artist).tint(Color.appAccent) }
                            .holdOptions(OptionHead(artist)) { suggestAgain(artist) }
                        }
                    } header: {
                        Text("Artists not suggested")
                    } footer: {
                        Text("Their songs stay out of suggestions; they still play when you choose them.")
                    }
                }
                if !privateSongs.isEmpty {
                    Section {
                        ForEach(privateSongs) { item in
                            HiddenSongRow(item: item, action: "Count plays", icon: "eye") { library.togglePrivateSong(item) }
                        }
                    } header: {
                        Text("Plays kept private")
                    } footer: {
                        Text("They play as usual; their plays stay out of history, stats, mixes and scrobbles.")
                    }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if hidden.isEmpty, artists.isEmpty, snoozed.isEmpty, unsuggested.isEmpty, quietArtists.isEmpty, privateSongs.isEmpty {
                ContentUnavailableView("Nothing hidden", systemImage: "eye.slash",
                                       description: Text("Songs and artists you choose not to play or suggest, songs snoozed and songs kept private appear here."))
            }
        }
        .navigationTitle("Hidden")
    }
}

/// A song on the Hidden page, with its one way back (swipe or long press).
private struct HiddenSongRow: View {
    let item: MediaItem
    let action: String
    let icon: String
    let perform: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Artwork(url: item.thumbnail, size: 44, corner: 5)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).lineLimit(1)
                Text(item.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .swipeActions { Button(action, systemImage: icon, action: perform).tint(Color.appAccent) }
        .holdOptions(OptionHead(item)) { Button(action, systemImage: icon, action: perform) }
    }
}
