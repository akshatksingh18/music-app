import MusicCore
import SwiftUI
import UniformTypeIdentifiers

/// Settings: account, the page itself, playback switches, the tests and log, version.
struct SettingsView: View {
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LRCLIBClient.settingKey) private var syncedLyrics = true

    var body: some View {
        NavigationStack {
            Form {
                account
                playback
                WakeAlarmSection()
                OfflineSection()
                LibraryBackupSection()
                ScrobbleSection()
                AccountSyncSection()
                ShownSectionsSection<HomeSection>(key: HomeView.hiddenKey, orderKey: HomeView.orderKey, header: "Home",
                    footer: "Hidden sections leave Home; New from artists you follow is not loaded while hidden. Order of sections moves them. Your downloads still comes first offline.")
                ShownSectionsSection<LibraryShortcut>(key: LibraryView.hiddenKey, header: "Library",
                    footer: "Hidden rows leave Library only; Liked songs, playlists and Hidden always show.")
                Section {
                    Toggle("Time-synced lyrics from LRCLIB", isOn: $syncedLyrics)
                } header: {
                    Text("Lyrics")
                } footer: {
                    Text("Asks lrclib.net for lyrics that follow the song, sending only the song's title, artist, album and length. Off: YouTube Music's own plain lyrics only.")
                }
                Section {
                    let today = player.adTally.counts(on: Date())
                    LabeledContent("Ads removed today", value: "\(today.removed)")
                    LabeledContent("Ads that still started today", value: "\(today.played)")
                    NavigationLink("Tests and log") { TestPanel(player: player) }
                    Button("Reload the page") { player.reload() }
                    LabeledContent("Version", value: PlayerController.versionText)
                } footer: {
                    Text("Ad counts, the phase 0 checks, their counters and the log kept on this phone.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }

    private var account: some View {
        Section {
            LabeledContent("YouTube Music") {
                Text(player.state.loggedIn ? "Signed in" : "Not signed in")
                    .font(.footnote.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(player.state.loggedIn ? Color.appAccent.opacity(0.25) : Color.surfaceRaised, in: Capsule())
                    .foregroundStyle(player.state.loggedIn ? Color.appAccent : .secondary)
            }
            Button(player.state.loggedIn ? "Show the YouTube Music page" : "Sign in on the YouTube Music page") {
                dismiss()
                screens.showPage = true
            }
        } header: {
            Text("Account")
        } footer: {
            Text("Use the spare Google account only. Sign in or out from the page's profile button.")
        }
    }

    private var playback: some View {
        Section {
            Toggle("Remove ads", isOn: binding(\.adRemoval))
            Toggle("Keep playing when locked", isOn: binding(\.keepAlive))
            Toggle(isOn: binding(\.resumeOnReconnect)) {
                Text("Resume when headphones reconnect")
                Text("Also Bluetooth and the car, within 10 minutes of the pause")
            }
            Toggle(isOn: binding(\.rememberLongPlaces)) {
                Text("Carry on long mixes where you left off")
                Text("Tracks of 20 minutes or more")
            }
            Toggle(isOn: binding(\.skipNonMusic)) {
                Text("Skip non-music parts of videos")
                Text("Intros and talking in music videos, as marked on SponsorBlock")
            }
            Toggle("App's own lock-screen controls", isOn: binding(\.ownLockScreen))
        } header: {
            Text("Playback")
        } footer: {
            Text("Changing ad removal reloads the page. Keep playing when locked runs silent audio so iOS keeps the app awake. Skipping asks SponsorBlock with only the first 4 characters of a scrambled form of each song's ID, no account or cookies.")
        }
    }

    private func binding(_ key: WritableKeyPath<TestSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { player.settings[keyPath: key] },
            set: { value in
                var settings = player.settings
                settings[keyPath: key] = value
                player.updateSettings(settings)
            })
    }
}

/// Settings → Home and Settings → Library: which sections or rows show (all by default).
struct ShownSectionsSection<Item: HideableSection>: View {
    let header: String
    let footer: String
    /// Where the chosen order is kept, for sections that can be reordered.
    let orderKey: String?
    @AppStorage private var hidden: String

    init(key: String, orderKey: String? = nil, header: String, footer: String) {
        _hidden = AppStorage(wrappedValue: "", key)
        self.orderKey = orderKey
        self.header = header
        self.footer = footer
    }

    var body: some View {
        Section {
            ForEach(Array(Item.allCases)) { item in
                Toggle(item.title, isOn: Binding(
                    get: { !Item.hidden(in: hidden).contains(item) },
                    set: { hidden = Item.storing(item, shown: $0, in: hidden) }))
            }
            if !Item.hidden(in: hidden).isEmpty {
                Button("Show all") { hidden = "" }
            }
            if let orderKey {
                NavigationLink("Order of sections") { SectionOrderView<Item>(key: orderKey, title: header) }
            }
        } header: {
            Text(header)
        } footer: {
            Text(footer)
        }
    }
}

/// Drag sections into the order they show in (hidden ones keep their place for when shown).
private struct SectionOrderView<Item: HideableSection>: View {
    let title: String
    @AppStorage private var order: String

    init(key: String, title: String) {
        _order = AppStorage(wrappedValue: "", key)
        self.title = title
    }

    var body: some View {
        List {
            Section {
                ForEach(Item.ordered(in: order)) { Text($0.title) }
                    .onMove { from, to in
                        var items = Item.ordered(in: order)
                        items.move(fromOffsets: from, toOffset: to)
                        order = Item.storing(order: items)
                    }
            } footer: {
                Text("Drag a section to move it.")
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("\(title) order")
        .toolbar {
            if !order.isEmpty { Button("Reset") { order = "" } }
        }
    }
}

/// Saves the phone library to Files, keeps a daily copy in a chosen folder, and merges a saved
/// copy back in.
struct LibraryBackupSection: View {
    enum Picking { case restore, folder }

    @Environment(LibraryStore.self) private var library
    @AppStorage("lastLibraryBackup") private var lastBackup: Double = 0
    @AppStorage(AutoBackup.folderNameKey) private var autoFolder: String?
    @AppStorage(AutoBackup.lastKey) private var lastAuto: Double = 0
    @AppStorage(AutoBackup.problemKey) private var autoProblem: String?
    @State private var exporting = false
    @State private var picking: Picking?
    @State private var file: LibraryBackupFile?
    @State private var message: String?
    @State private var confirmingClear = false
    @AppStorage(LibraryStore.likeAddsKey) private var likeAdds = false
    @AppStorage(LibraryStore.rememberSearchesKey) private var rememberSearches = true

    var body: some View {
        Section {
            Button("Back up to Files") {
                do {
                    file = LibraryBackupFile(data: try library.backupData())
                    exporting = true
                } catch {
                    message = "Could not make the backup: \(error.localizedDescription)"
                }
            }
            Button("Restore from a backup") { picking = .restore }
            LabeledContent("Last backup", value: Self.when(lastBackup))
            if !LibraryFile.kept(beside: LibraryStore.fileURL).isEmpty {
                Text("A copy of a damaged library file is kept on the phone. Restore a backup to bring back what is missing.")
                    .font(.footnote).foregroundStyle(.orange)
            }
            if !library.library.history.isEmpty {
                ShareLink(item: CSVFile(name: "listening-history", content: .history(library.library.history)),
                          preview: SharePreview("Listening history (\(library.library.history.count) plays)")) {
                    Text("Export listening history")
                }
            }
            Toggle("Like songs you add to playlists", isOn: $likeAdds)
            Toggle("Remember searches", isOn: $rememberSearches)
            // The History page is hidden (Home's Recently played shows the same); clearing stays here.
            Button("Clear listening history", role: .destructive) { confirmingClear = true }
                .disabled(library.library.history.isEmpty)
                .confirmationDialog("Clear all \(library.library.history.count) plays" + (library.library.months.isEmpty ? "?" : " and past months?"), isPresented: $confirmingClear, titleVisibility: .visible) {
                    Button("Clear history", role: .destructive) { library.clearHistory() }
                } message: {
                    Text("Stats, skips, Recently played and the mixes start again from nothing. Likes and playlists stay. A library backup can bring the history back.")
                }
        } header: {
            Text("Your library")
        } footer: {
            Text("Likes, playlists and history live only on this phone. A sideloaded app can be deleted when its signing lapses, so keep a copy in Files or iCloud Drive. Restoring adds to what is here and removes nothing.")
        }
        Section {
            if let autoFolder {
                LabeledContent("Folder", value: autoFolder)
                LabeledContent("Last copy", value: Self.when(lastAuto))
                if let autoProblem {
                    Text(autoProblem).font(.footnote).foregroundStyle(.orange)
                }
                Button("Back up now") {
                    do {
                        try AutoBackup.write(library)
                        message = "Saved to \(autoFolder)."
                    } catch {
                        message = "Not saved: \(error.localizedDescription)"
                    }
                }
                Button("Change folder") { picking = .folder }
                Button("Turn off", role: .destructive) { AutoBackup.turnOff() }
            } else {
                Button("Choose a folder for daily copies") { picking = .folder }
            }
        } header: {
            Text("Automatic backup")
        } footer: {
            Text("Once a day, when you leave the app, it saves \"\(AutoBackup.fileName)\" in this folder, replacing the last copy. Pick a folder in iCloud Drive so the copy outlives the app.")
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: .json,
                      defaultFilename: "music-app-library-\(Date().formatted(.iso8601.year().month().day()))") { result in
            switch result {
            case .success:
                lastBackup = Date().timeIntervalSince1970
                message = "Saved: \(library.library.liked.count) liked songs, \(library.library.playlists.count) playlists, \(library.library.history.count) plays."
            case .failure(let error):
                message = "Not saved: \(error.localizedDescription)"
            }
            file = nil
        }
        // One importer for both jobs: two importers on one view do not both work.
        .fileImporter(isPresented: Binding(get: { picking != nil }, set: { if !$0 { picking = nil } }),
                      allowedContentTypes: picking == .folder ? [.folder] : [.json]) { result in
            let job = picking
            picking = nil
            switch job {
            case .folder: message = chooseFolder(result)
            default: message = restore(result)
            }
        }
        .alert("Library", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
        }
    }

    private static func when(_ time: Double) -> String {
        time == 0 ? "Never" : Date(timeIntervalSince1970: time).formatted(date: .abbreviated, time: .shortened)
    }

    private func chooseFolder(_ result: Result<URL, Error>) -> String {
        do {
            let url = try result.get()
            try AutoBackup.setFolder(url, library: library)
            return "A copy is in \(url.lastPathComponent) now, and a fresh one is saved there each day."
        } catch {
            return "That folder did not work: \(error.localizedDescription)"
        }
    }

    private func restore(_ result: Result<URL, Error>) -> String {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let summary = try library.restore(from: Data(contentsOf: url))
            if summary.isEmpty { return "Everything in that backup is already here." }
            return "Added \(summary.liked) liked songs, \(summary.playlists) playlists and \(summary.plays) plays."
        } catch {
            return error.localizedDescription
        }
    }
}

/// The plays kept on the phone as a CSV file for Share (written only when shared).
/// A CSV file to share, written when shared: the listening history (Settings) or a song list
/// (a phone playlist's or Liked songs' Export as CSV).
struct CSVFile: Transferable {
    enum Content {
        case history([Play])
        case songs([MediaItem])
    }

    let name: String
    let content: Content

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { file in
            let safe = file.name.map { "/:\\".contains($0) ? "-" : $0 }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(String(safe) + ".csv")
            let text = switch file.content {
            case .history(let plays): HistoryExport.csv(plays)
            case .songs(let items): PlaylistCSV.csv(items)
            }
            try Data(text.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}

struct LibraryBackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]

    var data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
