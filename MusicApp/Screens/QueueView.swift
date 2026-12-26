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
    @State private var drag = QueueDrag()

    var body: some View {
        VStack(spacing: 0) {
            header
            List(selection: $selection) {
                Group {
                    if history {
                        playedBefore
                    } else {
                        nowPlaying
                        queued
                        if !editMode.isEditing { otherQueue }
                        after
                    }
                }
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                .listRowBackground(Color.clear)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 32)
            .listSectionSpacing(.compact)
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .top) {
                if editMode.isEditing { selectionBar }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if !editMode.isEditing { tools } }
            .onChange(of: editMode.isEditing) { _, editing in if !editing { selection = [] } }
            .onChange(of: music.upNext.queued) { _, items in
                // Positions change as music advances, is sorted or is dragged.
                selection = []
                if items.isEmpty { editMode = .inactive }
            }
            // The app's toast sits under this sheet; Undo for the queue shows here too.
            .overlay(alignment: .bottom) { UndoToast().padding(.bottom, 92) }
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
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.sheet)
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(history ? "History" : "Queue").font(.title3.bold())
                Text(history ? "Songs played before this one" : "Playing \(Text(music.playingFrom ?? "YouTube Music").foregroundStyle(.white))")
                    .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer()
            if editMode.isEditing {
                Button("Done") { withAnimation { editMode = .inactive } }.fontWeight(.bold).frame(minHeight: 44)
            } else {
                OptionsButton("Queue") {
                    if !history, !music.upNext.queued.isEmpty {
                        Button("Edit queue", systemImage: "checkmark.circle") { withAnimation { editMode = .active } }
                    }
                    if !history, music.upNext.isShuffled, music.upNext.context.count > 2 {
                        Button("Shuffle again", systemImage: "shuffle") { music.shuffleAgain() }
                    }
                    Button("Save as playlist", systemImage: "text.badge.plus") {
                        name = music.playingFrom ?? "Queue"
                        naming = true
                    }
                } label: { MoreLabel() }
                .accessibilityLabel("Queue options")
            }
        }
        .buttonStyle(.tap)
        .padding(.horizontal, 16)
        .padding(.top, 24)
        .padding(.bottom, 4)
    }

    /// Spotify's row of buttons at the queue's end: shuffle, repeat, sleep timer, the radio's
    /// tunings and what played before.
    private var tools: some View {
        HStack(spacing: 8) {
            Button { music.toggleShuffle() } label: { QueueTool("Shuffle", "shuffle", on: music.upNext.isShuffled) }
                .accessibilityValue(music.upNext.isShuffled ? "On" : "Off")
            let mode = player.state.repeatMode
            Button { player.cycleRepeat() } label: { QueueTool("Repeat", mode == "one" ? "repeat.1" : "repeat", on: mode != "off") }
                .accessibilityValue(mode == "one" ? "One song" : mode == "all" ? "All" : "Off")
            OptionsButton("Sleep timer") { SleepOptions() } label: { QueueTool("Timer", "moon.zzz", on: music.sleepTimer != nil) }
                .accessibilityLabel("Sleep timer")
            let tunings = player.canStream ? music.tunings : []
            OptionsButton("Tune this radio") {
                ForEach(tunings) { tuning in
                    Toggle(tuning.title, isOn: Binding(get: { tuning.isSelected }, set: { _ in music.tune(tuning) }))
                }
            } label: { QueueTool("Tune", "slider.horizontal.3", on: false) }
                .accessibilityHint("Changes what this radio leans to")
                .disabled(tunings.count < 2)
                .opacity(tunings.count < 2 ? 0.4 : 1)
            Button { withAnimation { history.toggle() } } label: { QueueTool("History", "clock", on: history) }
                .accessibilityAddTraits(history ? .isSelected : [])
        }
        .buttonStyle(.tap)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(Color.sheet)
    }

    @ViewBuilder
    private var nowPlaying: some View {
        Section {
            if let item = music.nowPlayingItem {
                HStack(spacing: 8) {
                    ItemRow(item: item, isCurrent: true, showsMore: false) {
                        if screens.showDockQueue { screens.playerAfterQueue = true }
                        dismiss()
                    }
                    .accessibilityHint("Opens Now Playing")
                    PlayingButton(size: 32)
                }
            } else if let last = music.resumeSong {
                ItemRow(item: last) { music.resume() }.accessibilityHint("Carries on where you left off")
            } else {
                Text(player.state.adShowing ? "Skipping an ad…" : "Nothing playing").foregroundStyle(.secondary)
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
            Section {
                ForEach(recent) { item in
                    ItemRow(item: item, isCurrent: false) {
                        music.playNext(item)
                        history = false
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var queued: some View {
        let items = music.upNext.queued
        if !items.isEmpty {
            Section {
                let rows = QueueRow.rows(items)
                ForEach(drag.shown(rows, in: .queued)) { row in
                    HStack(spacing: 4) {
                        ItemRow(item: row.item, isCurrent: false, showsMore: false) {
                            if editMode.isEditing {
                                selection.formSymmetricDifference([row.id])
                            } else {
                                music.playQueued(at: row.index, item: row.item)
                            }
                        }
                        if !editMode.isEditing {
                            DragBars(title: row.item.title, row: row, rows: rows, list: .queued, drag: $drag) { from, to in
                                if music.upNext.queued == items { music.moveQueued(from: from, to: to) }
                            }
                        }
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
                    Text("Next in queue • \(items.lengthSummary)").lineLimit(1)
                    Spacer()
                    // Shuffle and the sorts share one menu so the header fits a phone's width.
                    if items.count > 1 {
                        OptionsButton("Sort what is next in queue") {
                            if items.count > 2 {
                                Button("Shuffle", systemImage: "shuffle") { music.shuffleQueued() }
                            }
                            ForEach(UpNext.QueueOrder.allCases, id: \.self) { order in
                                Button(order.rawValue) { music.sortQueued(order) }
                            }
                        } label: { Text("Sort") }
                        .foregroundStyle(.white)
                        .padding(.trailing, 8)
                    }
                    Button("Clear") { music.clearQueued() }.foregroundStyle(.white)
                }
                .font(.footnote).foregroundStyle(.secondary)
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
            Section {
                let rows = QueueRow.rows(songs)
                ForEach(drag.shown(rows, in: .after)) { row in afterRow(row, rows: rows, songs: songs) }
                    .onMove { from, to in
                        if music.afterQueue == songs { music.moveAfter(from: from, to: to) }
                    }
            } header: {
                HStack(spacing: 4) {
                    Text("Next from: \(nextName)").lineLimit(1)
                    Text("• \(songs.lengthSummary)").fixedSize()
                }
                .font(.footnote).foregroundStyle(.secondary)
            } footer: {
                if let end = endTime {
                    Text("Ends at \(end.formatted(date: .omitted, time: .shortened))").font(.footnote).foregroundStyle(.secondary)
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

    /// A song after the queued ones: swipe right for the top of the queue, left to remove it, hold
    /// it for its menu, and drag it by its bars.
    private func afterRow(_ row: QueueRow, rows: [QueueRow], songs: [MediaItem]) -> some View {
        let item = row.item
        let last = rows.count - 1
        return HStack(spacing: 4) {
            ItemRow(item: item, isCurrent: false, showsMore: false) { if !editMode.isEditing { music.playAfter(at: row.index, item: item) } }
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
            if !editMode.isEditing {
                DragBars(title: item.title, row: row, rows: rows, list: .after, drag: $drag) { from, to in
                    if music.afterQueue == songs { music.moveAfter(from: from, to: to) }
                }
            }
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
}
