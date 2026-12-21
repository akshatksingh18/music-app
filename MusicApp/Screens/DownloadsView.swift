import MusicCore
import SwiftUI

/// Songs on the phone: the ones downloaded (a song, album, playlist or liked songs) and, when
/// that setting is on, songs played to the end. They play with no connection; Play and Shuffle
/// always play from the phone. The Downloading section shows the queue.
struct DownloadsView: View {
    enum Order: String, CaseIterable { case recent = "Recently downloaded", title = "Title", artist = "Artist", album = "Album", plays = "Most played", played = "Recently played" }

    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var lists = true
    @State private var filter = ""
    @State private var order: Order = .recent

    private var downloads: Downloads { player.downloads }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                let items = shown
                Text("\(MusicService.songs(downloads.songs.count)) ready")
                    .font(.title2.bold()).padding(.bottom, 8)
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
                    Picker("View downloads", selection: $lists) {
                        Text("Lists").tag(true)
                        Text("Songs").tag(false)
                    }
                    .pickerStyle(.segmented).padding(.bottom, 10)
                    HStack(spacing: 8) {
                        FindField(prompt: "Find in downloads", text: $filter)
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
                        Button("Play", systemImage: "play.fill") { music.playDownloads(within: items) }
                            .buttonStyle(.borderedProminent)
                        Button("Shuffle", systemImage: "shuffle") { music.playDownloads(shuffled: true, within: items) }
                            .buttonStyle(.bordered)
                    }
                    .disabled(items.isEmpty)
                    .padding(.bottom, 10)
                    if lists {
                        OfflineLists(filter: filter)
                        SectionHeader(filter.isEmpty && order == .recent ? "Recently downloaded" : "Songs")
                    }
                    ForEach(lists && filter.isEmpty ? Array(items.prefix(8)) : items) { item in
                        ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                            music.playDownloads(startingWith: item.videoId, within: items)
                        }
                    }
                    if lists && items.count > 8 && filter.isEmpty {
                        Button("See all songs") { lists = false }.padding(.vertical, 12)
                    }
                    if items.isEmpty {
                        Text("No matching songs.").foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Downloads")
    }

    private var shown: [MediaItem] {
        let found = downloads.items.matching(filter)
        switch order {
        case .recent: return found
        case .title: return found.sortedByTitle()
        case .artist: return found.sortedBy(\.artist)
        case .album: return found.sortedBy(\.album)
        case .plays: return library.library.mostPlayedFirst(found)
        case .played: return library.library.recentlyPlayedFirst(found)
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

/// Settings → Downloads & storage: also keeping songs played to the end, their storage limit, and removing
/// downloads.
struct OfflineSection: View {
    let query: String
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
            if SettingsTopic.storage.includes(.onRepeat, query: query) {
                Toggle(isOn: Binding(get: { music.keepsOnRepeat }, set: { music.setKeepsOnRepeat($0) })) {
                    Text("Keep On repeat downloaded")
                    Text("Your most played songs of the last 30 days, kept up to date")
                }
            }
            if SettingsTopic.storage.includes(.cellular, query: query) {
                Toggle("Download using mobile data", isOn: setting(\.downloadOnMobileData))
            }
            if SettingsTopic.storage.includes(.cache, query: query) {
                Toggle("Also keep songs played to the end", isOn: setting(\.keepPlayedSongs))
                Picker("Limit for those", selection: Binding(get: { downloads.limitMB }, set: { downloads.setLimit($0) })) {
                    ForEach(OfflineLibrary.limitChoices, id: \.self) { megabytes in
                        Text(DownloadsView.size(megabytes * 1_000_000)).tag(megabytes)
                    }
                }
            }
            if SettingsTopic.storage.includes(.files, query: query) {
                LabeledContent("Downloaded", value: "\(MusicService.songs(downloads.songs.count)) · \(DownloadsView.size(downloads.totalBytes))")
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
            }
        } header: {
            Text("Downloads & storage")
        } footer: {
            Text("Without mobile data, downloads wait for Wi-Fi. Downloads stay until you remove them. On repeat downloads new additions automatically. Songs played to the end use audio already received. Changing that switch reloads the page. Past the limit, unliked songs go first, least recently played first.")
        }
    }
}
