import SwiftUI

/// Car mode: the song in large type and three huge buttons, the screen kept awake, and swipes
/// left and right for the next and previous song. Opened from the player's menu.
struct CarModeView: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var tapped = 0

    var body: some View {
        let state = player.state
        let item = music.current?.videoId == state.videoId ? music.current : state.item
        let liked = library.isLiked(item?.videoId)
        VStack(spacing: 0) {
            HStack {
                Button("Close car mode", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.title)
                    .frame(width: 64, height: 64)
                Spacer()
                if let item {
                    Button(liked ? "Liked" : "Like", systemImage: liked ? "heart.fill" : "heart") {
                        library.toggleLike(item)
                        tapped += 1
                    }
                    .labelStyle(.iconOnly)
                    .font(.largeTitle)
                    .foregroundStyle(liked ? Color.appAccent : .primary)
                    .frame(width: 72, height: 64)
                }
            }
            .buttonStyle(.plain)

            Spacer()
            VStack(spacing: 10) {
                Text(state.adShowing ? "Skipping an ad…" : (state.title.isEmpty ? "Nothing playing" : state.title))
                    .font(.system(size: 40, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                Text(state.adShowing ? "" : state.artist)
                    .font(.title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if let from = music.playingFrom {
                    Text(from).font(.title3).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            Spacer()

            HStack(spacing: 0) {
                bigButton("Previous", "backward.fill", size: 54) { player.control(.previous) }
                bigButton(state.isPlaying ? "Pause" : "Play", state.isPlaying ? "pause.fill" : "play.fill", size: 80) {
                    player.control(.toggle)
                }
                .foregroundStyle(Color.appAccent)
                bigButton("Next", "forward.fill", size: 54) { player.control(.next) }
            }
            .frame(height: 180)
            .padding(.bottom, 24)
        }
        .padding(.horizontal, 20)
        .background(Color.black.ignoresSafeArea())
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                player.control(drag.translation.width < 0 ? .next : .previous)
                tapped += 1
            }
        )
        .sensoryFeedback(.impact(weight: .medium), trigger: tapped)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .preferredColorScheme(.dark)
    }

    private func bigButton(_ title: String, _ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button {
            action()
            tapped += 1
        } label: {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.system(size: size))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
