import MusicCore
import SwiftUI
import UniformTypeIdentifiers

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
        } header: {
            Text("Library backup")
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
