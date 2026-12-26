import SwiftUI
import UIKit

/// An artwork image filling whatever frame it is given (cropped), for the artist page's
/// full-width picture and the player's blurred background; empty until it loads.
struct ArtworkFill: View {
    let url: URL?
    var pixels = 900

    @State private var image: UIImage?
    @State private var shownURL: URL?

    var body: some View {
        let ready = shownURL == url ? image : url.flatMap { ArtworkLoader.shared.cached($0, pixels: pixels) }
        Color.clear
            .overlay {
                if let ready {
                    Image(uiImage: ready).resizable().scaledToFill()
                }
            }
            .clipped()
            // Clipping only hides: the cut-off part of the picture would still take taps meant for what is beside it.
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            .task(id: url) {
                guard let url else {
                    image = nil
                    shownURL = nil
                    return
                }
                if shownURL == url, image != nil { return }
                let loaded = await ArtworkLoader.shared.image(url, pixels: pixels)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.5)) {
                    image = loaded
                    shownURL = url
                }
            }
    }
}

/// The player's background (Spotify's): the song's colour (`SongColors`) at the top, fading
/// darker to the bottom; soft black until the artwork's colour is known.
struct PlayerBackdrop: View {
    @Environment(SongColors.self) private var colors

    var body: some View {
        ZStack {
            Color.appPage
            if let card = colors.card {
                LinearGradient(stops: [
                    .init(color: card, location: 0),
                    .init(color: card.mix(with: .black, by: 0.62), location: 0.9),
                    .init(color: card.mix(with: .black, by: 0.7), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// The white round Play and Pause of the player and the lyrics.
struct PlayingButton: View {
    var size: CGFloat = 64
    @Environment(MusicService.self) private var music

    var body: some View {
        Button { music.playPause() } label: {
            Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundStyle(Color.black)
                .offset(x: music.isPlaying ? 0 : size * 0.03)
                .frame(width: size, height: size)
                .background(Color.white, in: Circle())
        }
        .buttonStyle(.tap)
        .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
    }
}

/// The big round play button of list headers (Spotify's): teal, with a black symbol; Pause while
/// its own list plays.
struct PlayCircleButton: View {
    var label = "Play"
    var size: CGFloat = 48
    let source: PlaySource
    let action: () -> Void
    @Environment(MusicService.self) private var music

    var body: some View {
        let current = music.isCurrent(source)
        let pauses = current && music.isPlaying
        Button { if current { music.playPause() } else { action() } } label: {
            Image(systemName: pauses ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(Color.black)
                .offset(x: pauses ? 0 : size * 0.03)
                .frame(width: size, height: size)
                .background(Color.appAccent, in: Circle())
        }
        .buttonStyle(.tap)
        .accessibilityLabel(pauses ? "Pause" : label)
    }
}

/// The player's bar (Apple Music's): thin while playing, thicker while dragged; a tap or drag
/// shows the new place, and the song moves there when the finger lifts.
struct PlayerScrubber: View {
    /// Where the song is (or the drag), in seconds.
    let position: Double
    let length: Double
    let enabled: Bool
    /// The part being repeated, in teal.
    var part: ClosedRange<Double>?
    @Binding var scrubbing: Double?
    let seek: (Double) -> Void

    var body: some View {
        GeometryReader { geometry in
            let width = max(geometry.size.width, 1)
            let fraction = length > 0 ? min(max(position / length, 0), 1) : 0
            let active = scrubbing != nil
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22))
                Capsule().fill(Color.white).frame(width: width * fraction)
                if let part, length > 0 {
                    let start = min(part.lowerBound / length, 1), end = min(part.upperBound / length, 1)
                    Rectangle().fill(Color.appAccent).frame(width: max(width * (end - start), 3)).offset(x: width * start)
                }
            }
            .frame(height: active ? 10 : 4)
            // Spotify's dot at the place, hidden while dragged (the thick bar shows it then).
            .overlay(alignment: .leading) {
                Circle().fill(Color.white)
                    .frame(width: 12, height: 12)
                    .offset(x: width * fraction - 6)
                    .opacity(active || !enabled ? 0 : 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard enabled else { return }
                        scrubbing = min(max(drag.location.x / width, 0), 1) * length
                    }
                    .onEnded { _ in
                        guard enabled, let target = scrubbing else { return }
                        seek(target)
                        scrubbing = nil
                    }
            )
            .animation(.easeOut(duration: 0.15), value: active)
        }
        .frame(height: 26)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityElement()
        .accessibilityLabel("Position")
        .accessibilityValue("\(formatTime(position)) of \(formatTime(length))")
        .accessibilityAdjustableAction { direction in
            guard enabled else { return }
            switch direction {
            case .increment: seek(min(position + 10, max(length - 1, 0)))
            case .decrement: seek(max(position - 10, 0))
            @unknown default: break
            }
        }
    }
}
