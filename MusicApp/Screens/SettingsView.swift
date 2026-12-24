import MusicCore
import SwiftUI

struct SettingsRequest: Identifiable {
    let id = UUID()
    var query = ""
}

private enum SettingsGroup: String {
    case playback = "Playback & lyrics", downloads = "Downloads & storage"
    case library = "Home & Library", privacy = "Privacy & history"
    case backup = "Backup & restore", account = "Account & sync"
    case alarm = "Wake-up alarm", about = "About & diagnostics"

    var details: (icon: String, hint: String, topics: [SettingsTopic]) {
        switch self {
        case .playback: ("play.circle", "Headphones, lock screen, lyrics", [.playback, .lyrics])
        case .downloads: ("arrow.down.circle", "Wi-Fi, offline mode, storage", [.offline, .storage])
        case .library: ("books.vertical", "Sections, order, playlists", [.playlistLikes, .home, .library])
        case .privacy: ("lock", "Private session, searches, exports", [.privacy, .history])
        case .backup: ("icloud", "Files and daily copies", [.backup])
        case .account: ("person.circle", "YouTube Music, ListenBrainz", [.account, .sync, .scrobbling])
        case .alarm: ("alarm", "Schedule and playlist", [.alarm])
        case .about: ("info.circle", "Version, tests and log", [.diagnostics])
        }
    }
}

struct SettingsView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss
    @AppStorage(LRCLIBClient.settingKey) private var syncedLyrics = true
    @AppStorage(LibraryStore.likeAddsKey) private var likeAdds = false
    @AppStorage(LibraryStore.rememberSearchesKey) private var rememberSearches = true
    @State private var confirmingClear = false
    @State private var query: String

    init(query: String = "") {
        _query = State(initialValue: query)
    }

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Search settings", text: $query)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !query.isEmpty {
                        Button("Clear", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.tap)
                    }
                }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        offlineMode
                        privateSession
                    }
                    Section("Listening") { groups([.playback, .downloads, .library, .privacy]) }
                    Section("Account & app") { groups([.backup, .account, .alarm, .about]) }
                } else {
                    let matches = SettingsTopic.allCases.filter { $0.matches(query) }
                    if matches.isEmpty {
                        ContentUnavailableView.search(text: query)
                    } else {
                        controls(matches)
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .appPage()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .tint(Color.appAccent)
    }

    private func groups(_ items: [SettingsGroup]) -> some View {
        ForEach(items, id: \.self) { group in
            NavigationLink {
                Form { controls(group.details.topics) }
                    .appPage()
                    .navigationTitle(group.rawValue)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                    }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: group.details.icon).frame(width: 24).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(group.rawValue).font(.body.weight(.semibold))
                        Text(group.details.hint).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(minHeight: 44)
            }
        }
    }

    private var offlineMode: some View {
        Toggle("Offline mode", isOn: binding(\.offlineMode))
            .accessibilityHint("Plays saved songs only and pauses downloads")
    }

    private var privateSession: some View {
        Toggle("Private session", isOn: Binding(get: { music.isPrivate }, set: { music.setPrivate($0) }))
            .accessibilityHint("Ends six hours after the last song")
    }

    @ViewBuilder
    private func controls(_ topics: [SettingsTopic]) -> some View {
        ForEach(topics, id: \.self) { topic in
            switch topic {
            case .playback: playback
            case .lyrics: lyrics
            case .offline:
                Section {
                    offlineMode
                } footer: {
                    Text("Play saved songs only and pause downloads, even with a connection.")
                }
            case .storage: OfflineSection(query: query)
            case .playlistLikes:
                Section { Toggle("Like songs you add to playlists", isOn: $likeAdds) }
            case .home:
                ShownSectionsSection<HomeSection>(key: HomeView.hiddenKey, orderKey: HomeView.orderKey, header: "Home",
                    footer: "Hidden sections leave Home. New from artists you follow is not loaded while hidden. Your downloads still comes first offline.")
            case .library:
                ShownSectionsSection<LibraryShortcut>(key: LibraryView.hiddenKey, header: "Library",
                    footer: "Hide shortcuts in Library. Liked songs, playlists and Hidden always show.")
            case .privacy:
                Section {
                    privateSession
                } footer: {
                    Text("Keep plays out of listening history, stats, mixes and ListenBrainz. Ends six hours after the last song.")
                }
            case .history: history
            case .backup: LibraryBackupSection()
            case .account: account
            case .sync: AccountSyncSection()
            case .scrobbling: ScrobbleSection()
            case .alarm: WakeAlarmSection()
            case .diagnostics: diagnostics
            }
        }
    }

    private var history: some View {
        Section {
            if SettingsTopic.history.includes(.searches, query: query) {
                Toggle("Remember searches", isOn: $rememberSearches)
            }
            if SettingsTopic.history.includes(.plays, query: query) {
                if !library.library.history.isEmpty {
                    ShareLink(item: CSVFile(name: "listening-history", content: .history(library.library.history)),
                              preview: SharePreview("Listening history (\(library.library.history.count) plays)")) {
                        Text("Export listening history")
                    }
                }
                // The History page is hidden (Home's Recently played shows the same); clearing stays here.
                Button("Clear listening history", role: .destructive) { confirmingClear = true }
                    .disabled(library.library.history.isEmpty)
                    .confirmationDialog("Clear all \(library.library.history.count) plays" + (library.library.months.isEmpty ? "?" : " and past months?"), isPresented: $confirmingClear, titleVisibility: .visible) {
                        Button("Clear history", role: .destructive) { library.clearHistory() }
                    } message: {
                        Text("Stats, skips, Recently played and the mixes start again from nothing. Likes and playlists stay. A library backup can bring the history back.")
                    }
            }
        } header: {
            Text("History")
        }
    }

    private var lyrics: some View {
        Section {
            Toggle("Time-synced lyrics from LRCLIB", isOn: $syncedLyrics)
        } header: {
            Text("Lyrics")
        } footer: {
            Text("Asks lrclib.net for lyrics that follow the song, sending only the song's title, artist, album and length. Off: YouTube Music's own plain lyrics only.")
        }
    }

    private var diagnostics: some View {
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
            if SettingsTopic.playback.includes(.ads, query: query) {
                Toggle("Remove ads", isOn: binding(\.adRemoval))
            }
            if SettingsTopic.playback.includes(.background, query: query) {
                Toggle("Keep playing when locked", isOn: binding(\.keepAlive))
            }
            if SettingsTopic.playback.includes(.headphones, query: query) {
                Toggle(isOn: binding(\.resumeOnReconnect)) {
                    Text("Resume when headphones reconnect")
                    Text("Also Bluetooth and the car, within 10 minutes of the pause")
                }
            }
            if SettingsTopic.playback.includes(.longMixes, query: query) {
                Toggle(isOn: binding(\.rememberLongPlaces)) {
                    Text("Carry on long mixes where you left off")
                    Text("Tracks of 20 minutes or more")
                }
            }
            if SettingsTopic.playback.includes(.openResume, query: query) {
                Toggle(isOn: binding(\.resumeOnOpen)) {
                    Text("Resume when the app opens")
                    Text("The last song plays by itself, unless something else is playing")
                }
            }
            if SettingsTopic.playback.includes(.skip, query: query) {
                Toggle(isOn: binding(\.skipNonMusic)) {
                    Text("Skip non-music parts of videos")
                    Text("Intros and talking in music videos, as marked on SponsorBlock")
                }
            }
            if SettingsTopic.playback.includes(.lockScreen, query: query) {
                Toggle("App's own lock-screen controls", isOn: binding(\.ownLockScreen))
            }
            if SettingsTopic.playback.includes(.bedtime, query: query) { BedtimeControls() }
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

/// Settings → Home & Library: which sections or rows show (all by default).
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
