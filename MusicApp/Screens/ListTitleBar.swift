import SwiftUI

/// A list page's bar (Spotify's): empty over the page's own big title; once that has scrolled away,
/// the name in small type and a Play button.
private struct ListTitleBar: ViewModifier {
    let title: String
    /// How far down the page its big title ends.
    let after: CGFloat
    @Binding var scrolled: Bool
    /// Another bar sits under this one (the picked songs' actions): its background stays.
    let keepsBar: Bool
    let source: PlaySource?
    let play: (() -> Void)?
    @Environment(MusicService.self) private var music

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > after } action: { _, now in
                withAnimation(.easeOut(duration: 0.2)) { scrolled = now }
            }
            // Until the name has scrolled away nothing lies over the page's colour or picture.
            .toolbarBackgroundVisibility(scrolled || keepsBar ? .automatic : .hidden, for: .navigationBar)
            .scrollEdgeEffectHidden(!scrolled && !keepsBar, for: .top)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(title).font(.headline).lineLimit(1).opacity(scrolled ? 1 : 0).accessibilityHidden(!scrolled)
                }
                if scrolled, let play {
                    ToolbarItem(placement: .topBarTrailing) {
                        let current = source.map { music.isCurrent($0) } ?? false
                        let pauses = current && music.isPlaying
                        Button(pauses ? "Pause" : "Play", systemImage: pauses ? "pause.fill" : "play.fill") {
                            if current { music.playPause() } else { play() }
                        }
                        .tint(Color.appAccent)
                    }
                }
            }
    }
}

extension View {
    func listTitleBar(_ title: String, after: CGFloat, scrolled: Binding<Bool>, keepsBar: Bool = false, source: PlaySource? = nil,
                      play: (() -> Void)? = nil) -> some View {
        modifier(ListTitleBar(title: title, after: after, scrolled: scrolled, keepsBar: keepsBar, source: source, play: play))
    }

    /// A page's own colour from the top, fading into the black (Spotify's lists and categories).
    func topFade(_ color: Color) -> some View {
        background(alignment: .top) {
            LinearGradient(colors: [color, .clear], startPoint: .top, endPoint: .bottom)
                .frame(height: 420)
                .ignoresSafeArea(edges: .top)
                .accessibilityHidden(true)
        }
    }

    /// A find field fades as it goes up behind the bar, so the clear bar never shows it.
    func fadesUnderBar() -> some View {
        visualEffect { content, proxy in
            content.opacity(min(max((proxy.frame(in: .global).minY - 70) / 28, 0), 1))
        }
    }
}

/// The top of a playlist's page: its big cover in the middle, then the name and lines under it on
/// the left.
struct ListPageHeader<Cover: View, Lines: View>: View {
    let title: String
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24
    @ViewBuilder var cover: () -> Cover
    @ViewBuilder var lines: () -> Lines

    /// Where the name has scrolled away, for `listTitleBar`.
    static var end: CGFloat { 300 }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            cover()
                .shadow(color: .black.opacity(0.5), radius: 20, y: 12)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
            Text(title).font(.system(size: titleSize, weight: .bold)).lineLimit(3)
            lines().font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.top, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
