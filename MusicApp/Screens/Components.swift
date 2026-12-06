import AVKit
import MusicCore
import SwiftUI

extension Color {
    /// The one accent: teal, picked from the phase 1 mockups.
    static let appAccent = Color(red: 0x14 / 255, green: 0xA3 / 255, blue: 0x8B / 255)
    static let surface = Color(white: 0.11)
    static let surfaceRaised = Color(white: 0.17)
}

/// Screens shown above the tabs, opened from anywhere.
@MainActor
@Observable
final class AppScreens {
    var showPlayer = false
    var showQueue = false
    var showSettings = false
    /// The YouTube Music page itself, in front of the app's screens.
    var showPage = false
}

/// Pages pushed inside a tab.
enum Route: Hashable {
    case mood(Mood)
    case artist(String)
    case history
    case playlist(UUID)
}

/// Artwork from YouTube Music, or a plain tile while it loads or when there is none.
struct Artwork: View {
    let url: URL?
    var size: CGFloat
    var corner: CGFloat = 8
    var circle = false

    var body: some View {
        AsyncImage(url: url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(Color.surfaceRaised)
                    .overlay(Image(systemName: "music.note").foregroundStyle(.secondary))
            }
        }
        .frame(width: size, height: size)
        .clipShape(circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: corner)))
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.bold())
            Spacer()
            trailing().font(.subheadline)
        }
        .padding(.top, 22)
        .padding(.bottom, 10)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.init(title: title) { EmptyView() }
    }
}

/// One song or list as a row: artwork, title, subtitle, and the actions menu.
struct ItemRow: View {
    let item: MediaItem
    var isCurrent = false
    var showsDuration = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 48, corner: item.kind == .artist ? 24 : 6, circle: item.kind == .artist)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1).foregroundStyle(isCurrent ? Color.appAccent : .primary)
                        Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Menu {
                ItemActions(item: item)
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 32, height: 40)
            }
        }
        .padding(.vertical, 4)
        .contextMenu { ItemActions(item: item) }
    }

    private var subtitle: String {
        var text = item.subtitle.isEmpty ? item.artist : item.subtitle
        if showsDuration, let duration = item.duration { text += (text.isEmpty ? "" : " · ") + formatTime(duration) }
        return text
    }
}

/// A square card for an album, playlist, mix or song in a shelf.
struct ItemCard: View {
    let item: MediaItem
    var size: CGFloat = 140
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Artwork(url: item.artwork(size: 400), size: size, corner: item.kind == .artist ? size / 2 : 8, circle: item.kind == .artist)
                Text(item.title).font(.subheadline).lineLimit(1)
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(width: size, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { ItemActions(item: item) }
    }
}

/// The actions every song or list offers, in its menu and on a long press.
struct ItemActions: View {
    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        if item.kind != .artist {
            Button("Play", systemImage: "play.fill") { music.play(item) }
        }
        if item.isTrack {
            Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") { music.playNext(item) }
            Button("Add to queue", systemImage: "text.append") { music.addToQueue(item) }
            Button("Start radio", systemImage: "dot.radiowaves.left.and.right") { music.startRadio(item) }
            let liked = library.isLiked(item.videoId)
            Button(liked ? "Remove from liked songs" : "Like", systemImage: liked ? "heart.slash" : "heart") {
                library.toggleLike(item)
            }
            Menu("Add to playlist", systemImage: "text.badge.plus") {
                if library.library.playlists.isEmpty {
                    Text("Make a playlist in Library first")
                }
                ForEach(library.library.playlists) { playlist in
                    Button(playlist.name) { library.add(item, toPlaylist: playlist.id) }
                }
            }
        }
    }
}

/// The system output picker (AirPlay, Bluetooth, speaker).
struct OutputPicker: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .secondaryLabel
        picker.activeTintColor = UIColor(Color.appAccent)
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

/// Shown when a page from YouTube Music could not load.
struct LoadProblem: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Text(message).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Try again", action: retry).buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    }
}

func formatTime(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds >= 0 else { return "0:00" }
    let total = Int(seconds.rounded(.down))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let rest = total % 60
    return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, rest) : String(format: "%d:%02d", minutes, rest)
}

/// Retries a page request a few times while YouTube Music is still starting.
@MainActor
func loadWithRetry<Value>(_ attempts: Int = 4, _ work: () async throws -> Value) async throws -> Value {
    var lastError: Error?
    for attempt in 0..<attempts {
        do {
            return try await work()
        } catch {
            lastError = error
            if attempt < attempts - 1 { try? await Task.sleep(for: .seconds(2)) }
        }
    }
    throw lastError ?? PlayerController.PageError.noAnswer
}
