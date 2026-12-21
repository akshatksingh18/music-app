import MusicCore
import SwiftUI

struct PlaylistAvailability: View {
    let tracks: [MediaItem]
    @Binding var downloadedOnly: Bool
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    var body: some View {
        let ids = Set(tracks.compactMap(\.videoId))
        let ready = ids.intersection(player.downloads.songs.map(\.videoId)).count
        let pending = ids.intersection(player.downloader.state.saved.compactMap(\.videoId)).count
        if !ids.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Button { screens.open(.downloads) } label: {
                    let status = pending == 0 ? "" : " · " + (player.downloader.waitingReason ?? "\(pending) downloading")
                    Label("\(ready) of \(ids.count) ready" + status, systemImage: "arrow.down.circle")
                        .font(.subheadline).foregroundStyle(Color.appAccent)
                        .frame(minHeight: 38)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens downloads")
                HStack {
                    chip("All songs", false)
                    chip("Downloaded", true)
                }
            }
        }
    }

    private func chip(_ title: String, _ on: Bool) -> some View {
        Button { downloadedOnly = on } label: {
            Text(title).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14).padding(.vertical, 7)
                .background(downloadedOnly == on ? Color.appAccent : Color.surface, in: Capsule())
                .foregroundStyle(downloadedOnly == on ? Color.black : Color.primary)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(downloadedOnly == on ? .isSelected : [])
    }
}
