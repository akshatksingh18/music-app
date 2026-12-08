import MusicCore
import SwiftUI

/// Songs on the phone: the ones downloaded (a song, album, playlist or liked songs) and, when
/// that setting is on, songs played to the end. They play with no connection; Play and Shuffle
/// always play from the phone. The Downloading section shows the queue.
struct DownloadsView: View {
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @State private var filter = ""

    private var downloads: Downloads { player.downloads }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let items = shown
                DownloadingSection()
                Text(summary).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 10)
                if downloads.songs.isEmpty {
                    Text("Tap Download on a song's menu, an album, a playlist or Liked songs. Downloaded songs play here with no connection.")
                        .foregroundStyle(.secondary).padding(.vertical, 30)
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Find in downloads", text: $filter).autocorrectionDisabled()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                    .padding(.bottom, 10)
                    HStack(spacing: 10) {
                        Button("Play", systemImage: "play.fill") { music.playDownloads() }
                            .buttonStyle(.borderedProminent)
                        Button("Shuffle", systemImage: "shuffle") { music.playDownloads(shuffled: true) }
                            .buttonStyle(.bordered)
                    }
                    .padding(.bottom, 10)
                    ForEach(items) { item in
                        ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                            music.playDownloads(startingWith: item.videoId)
                        }
                    }
                    if items.isEmpty {
                        Text("No downloads match.").foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Downloads")
    }

    private var shown: [MediaItem] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        let items = downloads.items
        guard !query.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
    }

    private var summary: String {
        let count = downloads.songs.count
        return "\(count) song\(count == 1 ? "" : "s") · \(Self.size(downloads.totalBytes)) on this phone"
    }

    static func size(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Settings → Offline: also keeping songs played to the end, their storage limit, and removing
/// downloads.
struct OfflineSection: View {
    @Environment(PlayerController.self) private var player
    @State private var confirmRemove = false

    var body: some View {
        let downloads = player.downloads
        Section {
            Toggle("Also keep songs played to the end", isOn: Binding(
                get: { player.settings.keepPlayedSongs },
                set: { value in
                    var settings = player.settings
                    settings.keepPlayedSongs = value
                    player.updateSettings(settings)
                }))
            Picker("Limit for those", selection: Binding(get: { downloads.limitMB }, set: { downloads.setLimit($0) })) {
                ForEach(OfflineLibrary.limitChoices, id: \.self) { megabytes in
                    Text(DownloadsView.size(megabytes * 1_000_000)).tag(megabytes)
                }
            }
            LabeledContent("Downloaded", value: "\(downloads.songs.count) songs · \(DownloadsView.size(downloads.totalBytes))")
            if !downloads.songs.isEmpty {
                Button("Remove all downloads", role: .destructive) { confirmRemove = true }
                    .confirmationDialog("Remove all \(downloads.songs.count) downloads from this phone?", isPresented: $confirmRemove, titleVisibility: .visible) {
                        Button("Remove all", role: .destructive) {
                            player.stopSaved()
                            downloads.removeAll()
                        }
                    }
            }
        } header: {
            Text("Offline")
        } footer: {
            Text("Downloads are the songs, albums and playlists you download; they stay until you remove them. Kept songs are copied from what the page already received (no extra downloading); past their limit, the ones you have not liked go first, least recently played first. Changing keeping reloads the page.")
        }
    }
}
