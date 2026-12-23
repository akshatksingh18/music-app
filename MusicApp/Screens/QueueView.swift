import MusicCore
import SwiftUI

/// The queue: the song playing, the songs queued in the app (reorder, remove, clear), then what
/// plays after them (the rest of a phone list, or YouTube Music's own queue).
struct QueueView: View {
    @Environment(AppScreens.self) private var screens
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var history = false
    @State private var naming = false
    @State private var name = ""
    @State private var saved = false
    @State private var editMode: EditMode = .inactive
    /// Queued songs picked while editing (their places), for the actions bar.
    @State private var selection = Set<Int>()

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                if !editMode.isEditing {
                    Picker("Queue view", selection: $history) {
                        Text("Up next").tag(false)
                        Text("History").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .listRowSeparator(.hidden)
                }
                if history {
                    playedBefore
                } else {
                    nowPlaying
                    if !editMode.isEditing { modes.listRowSeparator(.hidden) }
                    queued
                    if !editMode.isEditing { otherQueue }
                    after
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .top) {
                if editMode.isEditing { selectionBar }
            }
            .onChange(of: editMode.isEditing) { _, editing in if !editing { selection = [] } }
            .onChange(of: music.upNext.queued) { _, items in
                // Positions change as music advances, is sorted or is dragged.
                selection = []
                if items.isEmpty { editMode = .inactive }
            }
            // The app's toast sits under this sheet; Undo for the queue shows here too.
            .overlay(alignment: .bottom) { UndoToast().padding(.bottom, 16) }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !history, !music.upNext.queued.isEmpty {
                        Button(editMode.isEditing ? "Done" : "Edit") {
                            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                        }
                        .fontWeight(editMode.isEditing ? .bold : .regular)
                    }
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
        }
        .presentationDetents([.large])
    }

    @ViewBuilder
    private var nowPlaying: some View {
        Section {
            if let item = music.nowPlayingItem {
                ItemRow(item: item, isCurrent: true) {
                    if screens.showDockQueue { screens.playerAfterQueue = true }
                    dismiss()
                }
                .accessibilityHint("Opens Now Playing")
            } else {
                Text(player.state.adShowing ? "Skipping an ad…" : "Nothing playing").foregroundStyle(.secondary)
            }
        } header: {
            Text("Now playing")
        } footer: {
            if let end = endTime {
                Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
            }
        }
    }

    /// When the queue and the phone list run out: only for lists that end (not YouTube Music's
    /// endless queue or Repeat all), with a known length for the song playing.
    private var endTime: Date? {
        let state = player.state
        let upcoming = music.upNext.queued + music.upNext.context
        guard state.item != nil, state.duration > 0, !upcoming.isEmpty, music.upNext.isPhoneList,
              state.repeatMode == "off" else { return nil }
        let now = Date()
        guard let end = upcoming.endTime(leftOfSong: state.duration - player.position(at: now), now: now) else { return nil }
        // A faster speed ends everything sooner.
        return now.addingTimeInterval(end.timeIntervalSince(now) / max(player.speed, 0.25))
    }

    /// The last songs played before this one (Spotify's Recently played in the queue): tap one to
    /// play it next.
    @ViewBuilder
    private var playedBefore: some View {
        let current = player.state.videoId
        var seen = Set([current].compactMap { $0 })
        // History is newest first; the list reads oldest to newest, down to the song playing.
        let recent = Array(library.library.history.map(\.item)
            .filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
            .prefix(5).reversed())
        if recent.isEmpty {
            Text("No previous songs yet.").foregroundStyle(.secondary)
        } else {
            Section("Played before") {
                ForEach(recent) { item in
                    ItemRow(item: item) {
                        music.playNext(item)
                        history = false
                    }
                    .opacity(0.7)
                }
            }
        }
    }

    @ViewBuilder
    private var queued: some View {
        let items = music.upNext.queued
        if !items.isEmpty {
            Section {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 4) {
                        ItemRow(item: item) {
                            if editMode.isEditing {
                                selection.formSymmetricDifference([index])
                            } else {
                                music.playQueued(at: index, item: item)
                            }
                        }
                        if !editMode.isEditing && items.count > 1 {
                            Button {
                                guard music.upNext.queued.indices.contains(index),
                                      music.upNext.queued[index].id == item.id else { return }
                                music.moveQueued(from: IndexSet(integer: index), to: index == 0 ? 2 : index - 1)
                            } label: {
                                Image(systemName: index == 0 ? "arrow.down" : "arrow.up")
                                    .frame(width: 44, height: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(index == 0 ? "Move \(item.title) down" : "Move \(item.title) up")
                        }
                    }
                    .tag(index)
                }
                .onDelete { if music.upNext.queued == items { music.removeQueued(at: $0) } }
                .onMove { from, to in
                    if music.upNext.queued == items { music.moveQueued(from: from, to: to) }
                }
            } header: {
                HStack {
                    Text("Added by you")
                    Text("· \(items.lengthSummary)").foregroundStyle(.secondary).fixedSize()
                    Spacer()
                    // Shuffle and the sorts share one menu so the header fits a phone's width.
                    if items.count > 1 {
                        Menu("Sort") {
                            if items.count > 2 {
                                Button("Shuffle", systemImage: "shuffle") { music.shuffleQueued() }
                            }
                            ForEach(UpNext.QueueOrder.allCases, id: \.self) { order in
                                Button(order.rawValue) { music.sortQueued(order) }
                            }
                        }
                        .font(.footnote)
                        .padding(.trailing, 8)
                    }
                    Button("Clear") { music.clearQueued() }.font(.footnote)
                }
            }
        }
    }

    /// Musicolet's multiple queues, two of them: set this queue aside, then switch back.
    @ViewBuilder
    private var otherQueue: some View {
        let count = music.upNext.queued.count
        let aside = music.upNext.aside.count
        if count > 0 || aside > 0 {
            Section {
                Button(aside == 0 ? "Set this queue aside" : count == 0 ? "Bring back your other queue"
                       : "Switch to your other queue", systemImage: "arrow.left.arrow.right") {
                    music.switchQueues()
                }
                .foregroundStyle(Color.appAccent)
            } footer: {
                Text(aside == 0 ? "Keeps these songs for later and empties the queue."
                     : "\(MusicService.songs(aside)) waiting\(count > 0 ? "; these \(count) take their place" : "").")
            }
        }
    }

    @ViewBuilder
    private var after: some View {
        let context = music.upNext.context
        if !context.isEmpty {
            Section {
                ForEach(Array(context.enumerated()), id: \.offset) { index, item in
                    HStack(spacing: 8) {
                        ItemRow(item: item) { music.playContext(at: index, item: item) }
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
            } header: {
                HStack(spacing: 4) {
                    Text("Next from \(music.upNext.contextName ?? music.playingFrom ?? "your list")").lineLimit(1)
                    Text("· \(context.lengthSummary)").foregroundStyle(.secondary).fixedSize()
                }
            }
        } else if !player.playsSavedFile, let page = music.queuePage, !page.upcoming.isEmpty {
            if page.tunings.count > 1, player.canStream { tunings(page.tunings) }
            Section("Next from \(music.playingFrom ?? "YouTube Music")") {
                ForEach(page.upcoming) { entry in
                    ItemRow(item: entry.item, showsDuration: true) { music.play(entry: entry) }
                        .queueSwipes(entry.item, music)
                }
            }
        } else if !player.playsSavedFile, let error = music.queueError {
            Section {
                LoadProblem(message: "The queue did not load: \(error)") { Task { await music.loadQueue() } }
            }
        }
    }

    /// YouTube Music's radio tunings: a chip refills what plays after the song with that leaning.
    private func tunings(_ tunings: [RadioTuning]) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tunings) { tuning in
                        Button(tuning.title) { music.tune(tuning) }
                            .font(.subheadline.weight(tuning.isSelected ? .bold : .regular))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(tuning.isSelected ? Color.appAccent : Color.white.opacity(0.08), in: Capsule())
                            .foregroundStyle(tuning.isSelected ? Color.black : Color.primary)
                            .accessibilityAddTraits(tuning.isSelected ? .isSelected : [])
                    }
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .listRowSeparator(.hidden)
        } header: {
            Text("Tune this radio")
        }
    }

    /// While editing: how many queued songs are picked, and Play next or Remove for them.
    private var selectionBar: some View {
        HStack(spacing: 18) {
            Text(selection.isEmpty ? "Pick songs" : "\(selection.count) picked").font(.subheadline.bold())
            Spacer()
            Group {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    music.moveQueuedToFront(IndexSet(selection))
                    selection = []
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    music.removeQueued(at: IndexSet(selection))
                    selection = []
                }
            }
            .labelStyle(.iconOnly)
            .font(.title3)
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var modes: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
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
                Menu("Sleep timer", systemImage: "moon.zzz") { SleepOptions() }
                    .tint(music.sleepTimer == nil ? Color.secondary : Color.appAccent)
            }
            .font(.subheadline)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
    }

    private var repeatTitle: String {
        switch player.state.repeatMode {
        case "one": "Repeat one"
        case "all": "Repeat all"
        default: "Repeat off"
        }
    }
}
