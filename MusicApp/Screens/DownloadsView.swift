import MusicCore
import SwiftUI

/// Songs on the phone: the ones downloaded (a song, album, playlist or liked songs) and, when
/// that setting is on, songs played to the end. They play with no connection; Play and Shuffle
/// always play from the phone. The Downloading section shows the queue.
struct DownloadsView: View {
    enum Order: String, CaseIterable { case recent = "Recently downloaded", title = "Title", artist = "Artist", album = "Album" }

    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @State private var filter = ""
    @State private var order: Order = .recent

    private var downloads: Downloads { player.downloads }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let items = shown
                DownloadingSection()
                HStack(alignment: .firstTextBaseline) {
                    Text(summary).font(.footnote).foregroundStyle(.secondary)
                    Spacer()
                    if !downloads.songs.isEmpty {
                        NavigationLink("Storage") { DownloadsStorageView() }.font(.footnote)
                    }
                }
                .padding(.bottom, 10)
                if downloads.songs.isEmpty {
                    Text("Tap Download on a song's menu, an album, a playlist or Liked songs. Downloaded songs play here with no connection.")
                        .foregroundStyle(.secondary).padding(.vertical, 30)
                } else {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                            TextField("Find in downloads", text: $filter).autocorrectionDisabled()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                        Menu {
                            Picker("Sort", selection: $order) {
                                ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down").frame(width: 36, height: 36)
                                .accessibilityLabel("Sort")
                        }
                    }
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
        let found = query.isEmpty ? items : items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
        let byTitle = { (a: MediaItem, b: MediaItem) in a.title.localizedCaseInsensitiveCompare(b.title) == .orderedAscending }
        func by(_ key: KeyPath<MediaItem, String>) -> [MediaItem] {
            found.sorted {
                let compared = $0[keyPath: key].localizedCaseInsensitiveCompare($1[keyPath: key])
                return compared == .orderedSame ? byTitle($0, $1) : compared == .orderedAscending
            }
        }
        switch order {
        case .recent: return found
        case .title: return found.sorted(by: byTitle)
        case .artist: return by(\.artist)
        case .album: return by(\.album)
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
    @Environment(MusicService.self) private var music
    @State private var confirmRemove = false

    private func setting(_ key: WritableKeyPath<TestSettings, Bool>) -> Binding<Bool> {
        Binding(get: { player.settings[keyPath: key] }, set: { value in
            var settings = player.settings
            settings[keyPath: key] = value
            player.updateSettings(settings)
        })
    }

    var body: some View {
        let downloads = player.downloads
        Section {
            Toggle("Offline mode", isOn: setting(\.offlineMode))
            Toggle(isOn: Binding(get: { music.keepsOnRepeat }, set: { music.setKeepsOnRepeat($0) })) {
                Text("Keep On repeat downloaded")
                Text("Your most played songs of the last 30 days, kept up to date")
            }
            Toggle("Download using mobile data", isOn: setting(\.downloadOnMobileData))
            Toggle("Also keep songs played to the end", isOn: setting(\.keepPlayedSongs))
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
                            player.downloader.cancelAll()
                            downloads.removeAll()
                        }
                    }
            }
        } header: {
            Text("Offline")
        } footer: {
            Text("Offline mode plays only downloads, even with a connection, and pauses downloading. Without mobile data, downloads wait for Wi-Fi. Downloads are the songs, albums and playlists you download; they stay until you remove them. Keeping On repeat downloads songs as they join it. Kept songs are copied from what the page already received (no extra downloading); past their limit, the ones you have not liked go first, least recently played first. Changing keeping reloads the page.")
        }
    }
}
