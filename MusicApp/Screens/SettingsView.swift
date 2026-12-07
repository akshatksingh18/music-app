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
                LibraryBackupSection()
                Section {
                    Toggle("Time-synced lyrics from LRCLIB", isOn: $syncedLyrics)
                } header: {
                    Text("Lyrics")
                } footer: {
                    Text("Asks lrclib.net for lyrics that follow the song, sending only the song's title, artist, album and length. Off: YouTube Music's own plain lyrics only.")
                }
                Section {
                    NavigationLink("Tests and log") { TestPanel(player: player) }
                    Button("Reload the page") { player.reload() }
                    LabeledContent("Version", value: PlayerController.versionText)
                } footer: {
                    Text("The phase 0 checks, their counters and the log kept on this phone.")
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
        let today = player.adTally.counts(on: Date())
        return Section {
            Toggle("Remove ads", isOn: binding(\.adRemoval))
            Toggle("Keep playing when locked", isOn: binding(\.keepAlive))
            Toggle("App's own lock-screen controls", isOn: binding(\.ownLockScreen))
            LabeledContent("Ads removed today", value: "\(today.removed)")
            LabeledContent("Ads that still started today", value: "\(today.played)")
        } header: {
            Text("Playback")
        } footer: {
            Text("Changing ad removal reloads the page. Keep playing when locked runs silent audio so iOS keeps the app awake.")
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

/// Saves the phone library to Files and merges a saved copy back in.
struct LibraryBackupSection: View {
    @Environment(LibraryStore.self) private var library
    @AppStorage("lastLibraryBackup") private var lastBackup: Double = 0
    @State private var exporting = false
    @State private var importing = false
    @State private var file: LibraryBackupFile?
    @State private var message: String?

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
            Button("Restore from a backup") { importing = true }
            LabeledContent("Last backup", value: lastBackup == 0 ? "Never" : Date(timeIntervalSince1970: lastBackup).formatted(date: .abbreviated, time: .shortened))
        } header: {
            Text("Your library")
        } footer: {
            Text("Likes, playlists and history live only on this phone. A sideloaded app can be deleted when its signing lapses, so keep a copy in Files or iCloud Drive. Restoring adds to what is here and removes nothing.")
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
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            message = restore(result)
        }
        .alert("Library", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK") { message = nil }
        } message: {
            Text(message ?? "")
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
