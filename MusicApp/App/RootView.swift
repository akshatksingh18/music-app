import SwiftUI

/// Phase 0 screen: a slim header with the Tests panel, then the YouTube Music page.
struct RootView: View {
    let player: PlayerController
    @State private var showingTests = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Music App")
                        .font(.headline)
                    Text(statusLine)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if player.isLoading {
                    ProgressView()
                }
                Button("Tests") { showingTests = true }
                    .buttonStyle(.bordered)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            Divider()
            WebViewContainer(webView: player.webView)
        }
        .sheet(isPresented: $showingTests) {
            TestPanel(player: player)
        }
    }

    private var statusLine: String {
        if let error = player.loadError { return "Page error: \(error)" }
        let ads = player.settings.adRemoval ? "Ad removal on" : "Ad removal off"
        if player.state.adShowing { return "\(ads) · skipping an ad" }
        if !player.state.title.isEmpty {
            return "\(ads) · \(player.state.isPlaying ? "Playing" : "Paused"): \(player.state.title)"
        }
        return ads
    }
}
