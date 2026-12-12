import MusicCore
import SwiftUI

/// Settings → Scrobbling: connect a ListenBrainz token, switch sending on and off, see what waits.
struct ScrobbleSection: View {
    @Environment(MusicService.self) private var music
    @State private var token = ""
    @State private var connecting = false

    var body: some View {
        @Bindable var scrobbler = music.scrobbler
        Section {
            if scrobbler.isConnected {
                Toggle("Send listens to ListenBrainz", isOn: $scrobbler.isEnabled)
                LabeledContent("Account", value: scrobbler.userName ?? "")
                LabeledContent("Waiting to send", value: "\(scrobbler.queue.pending.count)")
                if !scrobbler.queue.pending.isEmpty {
                    Button("Send now") { scrobbler.flush() }
                        .disabled(scrobbler.isSending || !scrobbler.isEnabled)
                }
                Button("Disconnect", role: .destructive) { scrobbler.disconnect() }
            } else {
                SecureField("ListenBrainz user token", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button(connecting ? "Checking…" : "Connect") {
                    connecting = true
                    Task {
                        if await scrobbler.connect(token: token) { token = "" }
                        connecting = false
                    }
                }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty || connecting)
            }
            if let problem = scrobbler.problem {
                Text(problem).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Scrobbling")
        } footer: {
            Text("Paste the user token from listenbrainz.org → Settings. A song counts once half of it, or 4 minutes, has played; each one sends its title, artist, album, length, start time and YouTube Music link. Nothing is sent in a private session. Disconnect forgets the token and listens not yet sent.")
        }
    }
}
