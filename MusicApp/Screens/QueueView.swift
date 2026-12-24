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
    /// Queued songs picked while editing (their rows), for the actions bar.
    @State private var selection = Set<String>()

    var body: some View {
        NavigationStack {
            List(selection: $selection) {
                Group {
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
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
            }
            .listStyle(.plain)
            .listSectionSpacing(.compact)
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
            } else if let last = music.resumeSong {
                ItemRow(item: last) { music.resume() }.accessibilityHint("Carries on where you left off")
            } else {
                Text(player.state.adShowing ? "Skipping an ad…" : "Nothing playing").foregroundStyle(.secondary)
            }
        } header: {
            Text(music.resumeSong == nil ? "Now playing" : "Where you left off")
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
              music.upNext.tail == nil, state.repeatMode == "off" else { return nil }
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
        // Newest first, like the history itself. Not lazy: that runs the filter twice, and `seen` drops all.
        let recent = Array(library.library.history.map(\.item)
            .filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
            .prefix(20))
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
                ForEach(QueueRow.rows(items)) { row in
                    HStack(spacing: 4) {
                        ItemRow(item: row.item, holdOpensMenu: false) {
                            if editMode.isEditing {
                                selection.formSymmetricDifference([row.id])
                            } else {
                                music.playQueued(at: row.index, item: row.item)
                            }
                        }
                        if !editMode.isEditing { DragBars(title: row.item.title) }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button("Play next", systemImage: "arrow.up.to.line") {
                            if music.upNext.queued == items { music.moveQueuedToFront(IndexSet(integer: row.index)) }
                        }
                        .tint(Color.appAccent)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("Remove", systemImage: "trash", role: .destructive) {
                            if music.upNext.queued == items { music.removeQueued(at: IndexSet(integer: row.index)) }
                        }
                    }
                    .accessibilityActions {
                        if row.index > 0 {
                            Button("Move up") { music.moveQueued(from: IndexSet(integer: row.index), to: row.index - 1) }
                        }
                        if row.index < items.count - 1 {
                            Button("Move down") { music.moveQueued(from: IndexSet(integer: row.index), to: row.index + 2) }
                        }
                    }
                }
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
                    .font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
            }
        }
    }

    @ViewBuilder
    private var after: some View {
        let songs = music.afterQueue
        if !songs.isEmpty {
            let tunings = music.tunings
            if tunings.count > 1, player.canStream, !editMode.isEditing { tuningChips(tunings) }
            Section {
                ForEach(QueueRow.rows(songs)) { row in afterRow(row, last: songs.count - 1) }
                    .onMove { from, to in
                        if music.afterQueue == songs { music.moveAfter(from: from, to: to) }
                    }
            } header: {
                HStack(spacing: 4) {
                    Text("Next from \(nextName)").lineLimit(1)
                    Text("· \(songs.lengthSummary)").foregroundStyle(.secondary).fixedSize()
                }
            }
        } else if !player.playsSavedFile, let error = music.queueError {
            Section {
                LoadProblem(message: "The queue did not load: \(error)") { Task { await music.loadQueue() } }
            }
        }
    }

    private var nextName: String {
        (music.pageOwnsQueue ? nil : music.upNext.contextName) ?? music.playingFrom ?? "YouTube Music"
    }

    /// A song after the queued ones: swipe right for the top of the queue, left to remove it, and
    /// drag it by its bars.
    private func afterRow(_ row: QueueRow, last: Int) -> some View {
        let item = row.item
        return HStack(spacing: 4) {
            ItemRow(item: item, holdOpensMenu: false) { if !editMode.isEditing { music.playAfter(at: row.index, item: item) } }
            // Smart shuffle's suggestions: + keeps one in the list.
            if music.upNext.isSuggested(item) {
                if music.canKeepSuggestions {
                    Button("Add to \(music.smartShuffleList?.name ?? "the list")", systemImage: "plus.circle") {
                        music.keepSuggestion(item)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(Color.appAccent)
                    .buttonStyle(.tap)
                } else {
                    Image(systemName: "sparkles").foregroundStyle(Color.appAccent).accessibilityLabel("Suggested")
                }
            }
            if !editMode.isEditing { DragBars(title: item.title) }
        }
        .selectionDisabled()
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button("Play next", systemImage: "arrow.up.to.line") { music.queueAfter(at: row.index, item: item) }
                .tint(Color.appAccent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button("Remove", systemImage: "trash", role: .destructive) { music.removeAfter(at: row.index, item: item) }
        }
        .accessibilityActions {
            if row.index > 0 {
                Button("Move up") { music.moveAfter(from: IndexSet(integer: row.index), to: row.index - 1) }
            }
            if row.index < last {
                Button("Move down") { music.moveAfter(from: IndexSet(integer: row.index), to: row.index + 2) }
            }
        }
    }

    /// YouTube Music's radio tunings: a chip refills what plays after the song with that leaning.
    private func tuningChips(_ tunings: [RadioTuning]) -> some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(tunings) { tuning in
                        Button { music.tune(tuning) } label: {
                            Text(tuning.title)
                                .font(.subheadline.weight(tuning.isSelected ? .bold : .regular))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(tuning.isSelected ? Color.appAccent : Color.white.opacity(0.08), in: Capsule())
                                .foregroundStyle(tuning.isSelected ? Color.black : Color.primary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                            .accessibilityAddTraits(tuning.isSelected ? .isSelected : [])
                    }
                }
            }
            .buttonStyle(.tap)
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
                    music.moveQueuedToFront(picked)
                    selection = []
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    music.removeQueued(at: picked)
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

    /// The places of the picked rows.
    private var picked: IndexSet {
        IndexSet(QueueRow.rows(music.upNext.queued).filter { selection.contains($0.id) }.map(\.index))
    }

    private var modes: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button("Shuffle", systemImage: "shuffle") {
                    music.toggleShuffle()
                }
                .tint(music.upNext.isShuffled ? Color.appAccent : Color.secondary)
                .accessibilityValue(music.upNext.isShuffled ? "On" : "Off")
                Button(repeatTitle, systemImage: player.state.repeatMode == "one" ? "repeat.1" : "repeat") {
                    player.cycleRepeat()
                }
                .tint(player.state.repeatMode == "off" ? Color.secondary : Color.appAccent)
                Menu("Sleep timer", systemImage: "moon.zzz") { SleepOptions() }
                    .tint(music.sleepTimer == nil ? Color.secondary : Color.appAccent)
            }
            .font(.subheadline)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
        }
        // Chips run to the screen's edges as they scroll.
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .padding(.horizontal, -16)
    }

    private var repeatTitle: String {
        switch player.state.repeatMode {
        case "one": "Repeat one"
        case "all": "Repeat all"
        default: "Repeat off"
        }
    }
}

/// One song in the queue: its place, and an ID that stays with it as others move (a song queued
/// twice has two).
private struct QueueRow: Identifiable {
    let id: String
    let index: Int
    let item: MediaItem

    static func rows(_ items: [MediaItem]) -> [QueueRow] {
        var seen: [String: Int] = [:]
        return items.enumerated().map { index, item in
            seen[item.id, default: 0] += 1
            return QueueRow(id: "\(item.id)#\(seen[item.id] ?? 1)", index: index, item: item)
        }
    }
}

/// The three bars: hold them (or the row) to drag the song up or down.
private struct DragBars: View {
    let title: String

    var body: some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.secondary)
            .frame(width: 36, height: 44)
            .contentShape(Rectangle())
            .accessibilityLabel("Reorder \(title)")
    }
}
