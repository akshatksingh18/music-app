import MusicCore
import SwiftUI

/// Songs saved on the phone: every song played to its end is kept here and plays with no
/// connection. Play and Shuffle always play from the phone.
struct DownloadsView: View {
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @State private var filter = ""

    private var downloads: Downloads { player.downloads }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let items = shown
                Text(summary).font(.footnote).foregroundStyle(.secondary).padding(.bottom, 10)
                if downloads.songs.isEmpty {
                    Text("Songs you play to the end are saved here, so they play with no connection. Saving is on in Settings → Offline.")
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
        return "\(count) song\(count == 1 ? "" : "s") · \(Self.size(downloads.totalBytes)) of \(Self.size(downloads.limitMB * 1_000_000)) · on this phone"
    }

    static func size(_ bytes: Int) -> String {
        ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

/// Settings → Offline: saving songs as they play, the storage limit, and removing downloads.
struct OfflineSection: View {
    @Environment(PlayerController.self) private var player
    @State private var confirmRemove = false

    var body: some View {
        let downloads = player.downloads
        Section {
            Toggle("Save songs as you play them", isOn: Binding(
                get: { player.settings.offlineTest },
                set: { value in
                    var settings = player.settings
                    settings.offlineTest = value
                    player.updateSettings(settings)
                }))
            Picker("Storage limit", selection: Binding(get: { downloads.limitMB }, set: { downloads.setLimit($0) })) {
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
            Text("Songs played to the end are copied from what the page already received (no extra downloading) and play with no connection from Library → Downloads. When the limit is reached, songs you have not liked go first, least recently played first. Changing saving reloads the page.")
        }
    }
}
