import MusicCore
import SwiftUI

/// The queue: the song playing, the songs queued in the app (reorder, remove, clear), then what
/// plays after them (the rest of a phone list, or YouTube Music's own queue).
struct QueueView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var naming = false
    @State private var name = ""
    @State private var saved = false

    var body: some View {
        NavigationStack {
            List {
                nowPlaying
                queued
                after
            }
            .listStyle(.plain)
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !music.upNext.queued.isEmpty { EditButton() }
                }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save as playlist", systemImage: "text.badge.plus") {
                        name = music.playingFrom ?? "Queue"
                        naming = true
                    }
                }
            }
            .alert("Save queue as playlist", isPresented: $naming) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    music.saveQueue(named: name)
                    saved = true
                }
            } message: {
                Text("The song playing and everything after it, as a playlist on this phone.")
            }
            .alert("Saved in Library", isPresented: $saved) { Button("OK") {} }
            .safeAreaInset(edge: .bottom) { modes }
            .task(id: player.state.videoId) { await music.loadQueue() }
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var nowPlaying: some View {
        Section("Now playing") {
            if let item = player.state.item {
                ItemRow(item: item, isCurrent: true) {}
            } else {
                Text(player.state.adShowing ? "Skipping an ad…" : "Nothing playing").foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var queued: some View {
        let items = music.upNext.queued
        if !items.isEmpty {
            Section {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    ItemRow(item: item) {}
                }
                .onDelete { music.removeQueued(at: $0) }
                .onMove { music.moveQueued(from: $0, to: $1) }
            } header: {
                HStack {
                    Text("Next from your queue")
                    Spacer()
                    Button("Clear") { music.clearQueued() }.font(.footnote)
                }
            }
        }
    }

    @ViewBuilder
    private var after: some View {
        let context = music.upNext.context
        if !context.isEmpty {
            Section("Next from \(music.upNext.contextName ?? music.playingFrom ?? "your list")") {
                ForEach(Array(context.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 8) {
                        ItemRow(item: item) { music.playContext(at: index) }
                        // Smart shuffle's suggestions: + keeps one in the list.
                        if music.upNext.isSuggested(item) {
                            if music.canKeepSuggestions {
                                Button("Add to \(music.smartShuffleList?.name ?? "the list")", systemImage: "plus.circle") {
                                    music.keepSuggestion(item)
                                }
                                .labelStyle(.iconOnly)
                                .font(.title3)
                                .foregroundStyle(Color.appAccent)
                                .buttonStyle(.plain)
                            } else {
                                Image(systemName: "sparkles").foregroundStyle(Color.appAccent).accessibilityLabel("Suggested")
                            }
                        }
                    }
                    .queueSwipes(item, music)
                }
            }
        } else if let page = music.queuePage, !page.upcoming.isEmpty {
            Section("Next from \(music.playingFrom ?? "YouTube Music")") {
                ForEach(page.upcoming) { entry in
                    ItemRow(item: entry.item, showsDuration: true) { music.play(entry: entry) }
                        .queueSwipes(entry.item, music)
                }
            }
        } else if let error = music.queueError {
            Section {
                LoadProblem(message: "The queue did not load: \(error)") { Task { await music.loadQueue() } }
            }
        }
    }

    private var modes: some View {
        HStack(spacing: 12) {
            Button("Shuffle", systemImage: "shuffle") {
                music.shuffleUpcoming()
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    await music.loadQueue()
                }
            }
            Button(repeatTitle, systemImage: player.state.repeatMode == "one" ? "repeat.1" : "repeat") {
                player.command("repeat")
            }
            .tint(player.state.repeatMode == "off" ? Color.secondary : Color.appAccent)
        }
        .buttonStyle(.bordered)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var repeatTitle: String {
        switch player.state.repeatMode {
        case "one": "Repeat one"
        case "all": "Repeat all"
        default: "Repeat off"
        }
    }
}
