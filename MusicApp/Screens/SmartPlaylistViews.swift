import MusicCore
import SwiftUI

/// A smart playlist (Library → + → New smart playlist): its rules in a line, Play and Shuffle,
/// and the songs its rules pick now, which change as you listen. Edit changes the rules; the
/// menu saves the songs as a phone playlist or deletes it.
struct SmartPlaylistView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var editing = false
    @State private var confirmingDelete = false
    @State private var duplicating = false

    var body: some View {
        if let smart = library.library.smartPlaylist(id) {
            let songs = library.library.songs(of: smart, now: Date(), isDownloaded: { player.downloads.contains($0) })
            List {
                PageRows {
                    Section {
                        Text(smart.summary).font(.footnote).foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Button("Play", systemImage: "play.fill") { music.play(list: songs, startingAt: 0, name: smart.name) }
                                .buttonStyle(.borderedProminent)
                            Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: songs, name: smart.name) }
                                .buttonStyle(.bordered)
                        }
                        .disabled(songs.isEmpty)
                    }
                    Section {
                        ForEach(Array(songs.enumerated()), id: \.element.id) { index, item in
                            ItemRow(item: item) { music.play(list: songs, startingAt: index, name: smart.name) }
                        }
                    } footer: {
                        Text(songs.isEmpty ? "No songs match these rules yet." : MusicService.songs(songs.count))
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle(smart.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis.circle") {
                        Button("Edit rules", systemImage: "slider.horizontal.3") { editing = true }
                        Button("Duplicate", systemImage: "plus.square.on.square") { duplicating = true }
                        SaveAsPlaylistButton(name: smart.name, items: songs)
                        Button("Delete smart playlist", systemImage: "trash", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .sheet(isPresented: $editing) { SmartPlaylistForm(smart: smart) }
            .sheet(isPresented: $duplicating) { SmartPlaylistForm(smart: smart.copy()) }
            .confirmationDialog("Delete \(smart.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    library.deleteSmartPlaylist(id)
                    dismiss()
                }
            } message: {
                Text("Its songs stay where they are.")
            }
        } else {
            Text("This smart playlist was deleted.").foregroundStyle(.secondary)
        }
    }
}

/// A smart playlist's row in Library and its search: name and rules, opening the playlist.
struct SmartPlaylistRow: View {
    let smart: SmartPlaylist
    var side: CGFloat? = nil

    var body: some View {
        NavigationLink(value: Route.smartPlaylist(smart.id)) {
            LibraryEntry(title: smart.name, subtitle: "Smart playlist · " + smart.summary, side: side) {
                IconTile(systemName: "wand.and.stars", size: $0)
            }
        }
        .buttonStyle(.plain)
    }
}

/// The rules of a new or existing smart playlist, with how many songs they pick as they change.
struct SmartPlaylistForm: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss
    @State var smart: SmartPlaylist

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $smart.name)
                    Picker("Songs from", selection: $smart.source) {
                        ForEach(SmartPlaylist.Source.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    TextField("By artist (any if empty)", text: $smart.artist)
                        .textInputAutocapitalization(.words)
                    TextField("Title contains (any if empty)", text: $smart.titleContains)
                    Toggle("Downloaded only", isOn: $smart.downloadedOnly)
                }
                Section {
                    Picker("Played in the last", selection: $smart.playedWithinDays) {
                        Text("Any time").tag(Int?.none)
                        ForEach(SmartPlaylist.dayChoices, id: \.self) { Text("\($0) days").tag(Int?.some($0)) }
                    }
                    Picker("Not played in the last", selection: $smart.notPlayedForDays) {
                        Text("Off").tag(Int?.none)
                        ForEach(SmartPlaylist.dayChoices, id: \.self) { Text("\($0) days").tag(Int?.some($0)) }
                    }
                    Stepper("At least \(smart.minimumPlays) play\(smart.minimumPlays == 1 ? "" : "s")",
                            value: $smart.minimumPlays, in: 0...50)
                } footer: {
                    Text("Plays count from the 90 days of history kept on the phone.")
                }
                Section {
                    Picker("At least this long", selection: $smart.minimumMinutes) {
                        Text("Any length").tag(Int?.none)
                        ForEach(SmartPlaylist.longerChoices, id: \.self) { Text("\($0) min").tag(Int?.some($0)) }
                    }
                    Picker("Shorter than", selection: $smart.maximumMinutes) {
                        Text("Any length").tag(Int?.none)
                        ForEach(SmartPlaylist.shorterChoices, id: \.self) { Text("\($0) min").tag(Int?.some($0)) }
                    }
                    Toggle("Leave out songs I skip often", isOn: $smart.leavesOutSkipped)
                } footer: {
                    Text("Skipped often is three times or more in 90 days. With a length chosen, songs of unknown length are left out.")
                }
                Section {
                    Picker("Order", selection: $smart.order) {
                        ForEach(SmartPlaylist.Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Limit", selection: $smart.limit) {
                        ForEach(SmartPlaylist.limitChoices, id: \.self) { Text("\($0) songs").tag(Int?.some($0)) }
                        Text("No limit").tag(Int?.none)
                    }
                } footer: {
                    Text("Matches now: \(MusicService.songs(library.library.songs(of: smart, now: Date(), isDownloaded: { player.downloads.contains($0) }).count))")
                }
            }
            .navigationTitle(library.library.smartPlaylist(smart.id) != nil ? "Edit rules" : "New smart playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        library.saveSmartPlaylist(smart)
                        dismiss()
                    }
                }
            }
        }
    }
}
