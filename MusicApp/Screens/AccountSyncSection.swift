import MusicCore
import SwiftUI

/// Settings → Account sync: keep likes, playlists and saved lists in step with the spare
/// YouTube Music account, see what waits, and decide on big removals.
struct AccountSyncSection: View {
    @Environment(MusicService.self) private var music
    @State private var confirmForget = false

    var body: some View {
        @Bindable var sync = music.accountSync
        Section {
            Toggle("Sync likes and playlists with the account", isOn: $sync.isEnabled)
            if sync.isEnabled {
                LabeledContent("Waiting to send", value: "\(sync.pending)")
                if let status = sync.status {
                    LabeledContent("Now", value: status)
                } else if let last = sync.lastInStep {
                    LabeledContent("In step", value: last.formatted(date: .omitted, time: .shortened))
                }
                if let held = sync.held {
                    Text(held).font(.footnote)
                    Button("Apply to the account", role: .destructive) { sync.allowRemovals() }
                    Button("Keep the account's") { sync.keepAccount() }
                }
                Button("Sync now") { sync.syncNow() }
                Button("Start over", role: .destructive) { confirmForget = true }
                    .confirmationDialog("Compare everything again?", isPresented: $confirmForget, titleVisibility: .visible) {
                        Button("Start over", role: .destructive) { sync.forget() }
                    } message: {
                        Text("The app forgets what the account holds and sends only what is missing. Phone playlists get new copies on the account; delete the old ones there.")
                    }
            }
            if let problem = sync.problem {
                Text(problem).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Account sync")
        } footer: {
            Text("Likes, playlists and saved albums go to the signed-in account, so YouTube Music on a laptop shows them; the account's new likes come here. Playlists go up as private copies, without order, notes or covers; playlists with private plays stay on the phone. Changes go out a few seconds apart, at most 200 a day, while the app is open. Nothing on the phone is removed because of the account, and large removals wait for you.")
        }
    }
}
