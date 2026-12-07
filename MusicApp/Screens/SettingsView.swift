import SwiftUI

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
