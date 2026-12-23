import MusicCore
import SwiftUI

/// Library → Listen later (Tripod's Someday list): songs, albums and playlists saved from their
/// menus, oldest first. A song leaves once it plays, a list once it starts; swiping removes one.
struct ListenLaterView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    var body: some View {
        let items = library.library.later
        List {
            PageRows {
                ForEach(items) { item in
                    ItemRow(item: item) {
                        if item.isTrack { music.play(item) } else { screens.openOrPlay(item, music) }
                    }
                    .swipeActions {
                        Button("Remove", systemImage: "clock.badge.xmark", role: .destructive) { library.toggleLater(item) }
                    }
                    .contextMenu { ItemActions(item: item) }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Listen later")
        .toolbar {
            let songs = items.filter(\.isTrack)
            if songs.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Play the songs", systemImage: "play.fill") { music.play(list: songs, startingAt: 0, name: "Listen later") }
                }
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView("Nothing to listen to later", systemImage: "clock",
                                       description: Text("A song's, album's or playlist's menu adds it here."))
            }
        }
    }
}
