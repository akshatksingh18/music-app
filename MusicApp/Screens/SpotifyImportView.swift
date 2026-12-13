import MusicCore
import SwiftUI
import UniformTypeIdentifiers

/// Brings liked songs and playlists over from a Spotify data export: pick the JSON files from
/// Files, then each song is found on YouTube Music and saved in the phone library.
struct SpotifyImportView: View {
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss

    @State private var export = SpotifyExport()
    @State private var files: [String] = []
    @State private var picking = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                if let progress = music.importProgress {
                    progressSections(progress)
                } else {
                    howTo
                    chosen
                }
            }
            .navigationTitle("Import from Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        music.clearImport()
                        dismiss()
                    }
                }
            }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .commaSeparatedText, .m3uPlaylist] + [UTType(filenameExtension: "m3u8")].compactMap { $0 }, allowsMultipleSelection: true) { result in
                read(result)
            }
        }
    }

    private var howTo: some View {
        Section {
            Text("1. On spotify.com, open Account → Privacy settings and request **Account data**.")
            Text("2. Spotify emails a link in a few days. Download the zip on this phone and open it in Files.")
            Text("3. Choose **YourLibrary.json** (liked songs), the **Playlist** files and, for your listening history, every **StreamingHistory** file (or the extended history's **Streaming_History_Audio** files) at once.")
            Text("Or choose **CSV** playlists (Exportify's Spotify playlists, another app's export or this app's Export as CSV: a Title or Track Name column, and Artist if there is one) or **M3U** playlists from another player.")
        } header: {
            Text("Get your Spotify data")
        } footer: {
            Text("The files are read on this phone. Each song is looked up on YouTube Music by its title and artist; nothing is sent to Spotify. A CSV or M3U file becomes a playlist named after it.")
        }
    }

    @ViewBuilder
    private var chosen: some View {
        Section {
            Button("Choose files", systemImage: "folder") { picking = true }
            ForEach(files, id: \.self) { name in
                Label(name, systemImage: "doc.text").foregroundStyle(.secondary)
            }
            if let problem {
                Text(problem).foregroundStyle(.red)
            }
        }
        if !export.isEmpty {
            Section {
                LabeledContent("Liked songs", value: "\(export.liked.count)")
                ForEach(export.playlists) { list in
                    LabeledContent(list.name, value: "\(list.tracks.count)")
                }
                if !export.listens.isEmpty {
                    LabeledContent("Listening history", value: "\(export.listens.count.formatted()) plays")
                }
                Button(importTitle, systemImage: "square.and.arrow.down") { music.startImport(export) }
                    .bold()
            } header: {
                Text("Found")
            } footer: {
                Text("Liked songs join Liked songs here; each playlist becomes a playlist on this phone. Listening history fills Stats, Months and Your year (plays under 30 seconds and podcasts are left out; importing it again replaces it). It takes about a third of a second per song looked up and keeps going if you close this screen.")
            }
        }
    }

    @ViewBuilder
    private func progressSections(_ progress: MusicService.ImportProgress) -> some View {
        Section {
            ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
            LabeledContent("Looked up", value: "\(progress.done) of \(progress.total)")
            LabeledContent("Found on YouTube Music", value: "\(progress.matched)")
            if progress.historyPlays > 0 {
                LabeledContent("Listening history", value: "\(progress.historyPlays.formatted()) plays in \(progress.historyMonths) months")
            }
            if progress.finished {
                LabeledContent("Added to liked songs", value: "\(progress.likedAdded)")
                LabeledContent("Playlists made", value: "\(progress.playlistsMade)")
            } else if progress.cancelled {
                Text("Stopping… songs found so far are kept.").foregroundStyle(.secondary)
            } else {
                Button("Stop", role: .destructive) { music.cancelImport() }
            }
        } header: {
            Text(progress.finished ? (progress.cancelled ? "Stopped" : "Done") : "Importing")
        }
        if progress.finished, !progress.missed.isEmpty {
            Section {
                ForEach(Array(progress.missed.prefix(200).enumerated()), id: \.offset) { _, name in
                    Text(name).font(.footnote)
                }
            } header: {
                Text("Not found (\(progress.missed.count))")
            } footer: {
                Text("Search for these by hand if you want them.")
            }
        }
    }

    private var importTitle: String {
        let songs = export.trackCount
        if export.listens.isEmpty { return "Import \(songs) songs" }
        return songs == 0 ? "Import listening history" : "Import \(songs) songs and history"
    }

    private func read(_ result: Result<[URL], Error>) {
        problem = nil
        switch result {
        case .failure(let error):
            problem = error.localizedDescription
        case .success(let urls):
            for url in urls {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    let before = export.trackCount + export.listens.count
                    let data = try Data(contentsOf: url)
                    let name = url.deletingPathExtension().lastPathComponent
                    switch url.pathExtension.lowercased() {
                    case "csv":
                        export.add(csv: String(decoding: data, as: UTF8.self), name: name)
                    case "m3u", "m3u8":
                        // Older .m3u files are often Latin-1 rather than UTF-8.
                        export.add(m3u: String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) ?? "", name: name)
                    default:
                        try export.add(json: data)
                    }
                    if !files.contains(url.lastPathComponent) {
                        files.append(url.lastPathComponent + (export.trackCount + export.listens.count == before ? " (nothing to import)" : ""))
                    }
                } catch {
                    problem = "\(url.lastPathComponent) could not be read: \(error.localizedDescription)"
                }
            }
        }
    }
}
