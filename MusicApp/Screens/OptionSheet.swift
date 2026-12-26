import MusicCore
import SwiftUI

/// What a menu is for, at the top of its sheet.
struct OptionHead {
    var title: String
    var detail = ""
    var cover: URL?
    var circle = false
    /// A phone playlist's own cover: its photo or its four artworks.
    var playlist: LocalPlaylist?

    init(_ playlist: LocalPlaylist, detail: String) {
        self.init(playlist.name, detail: detail)
        self.playlist = playlist
    }

    init(_ title: String, detail: String = "", cover: URL? = nil, circle: Bool = false) {
        self.title = title
        self.detail = detail
        self.cover = cover
        self.circle = circle
    }

    init(_ item: MediaItem) {
        let line = item.isTrack ? [item.artist, item.album].filter { !$0.isEmpty }.joined(separator: " • ") : item.subtitle
        self.init(item.title, detail: line.isEmpty ? item.artist : line, cover: item.thumbnail, circle: item.kind == .artist)
    }
}

/// Every menu of the app (Spotify's): a sheet from the bottom with what it is for, then flat rows
/// with an icon. As tall as its rows, up to most of the screen. A row closes the sheet first and
/// acts after, so what it opens (a question, another sheet, a page) is never lost behind it.
struct OptionSheet<Content: View>: View {
    let head: OptionHead
    /// A small third line (how often the song played here).
    var note: String?
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: (@MainActor () -> Void)?
    @State private var headHeight: CGFloat = 0
    @State private var rowsHeight: CGFloat = 0
    private static var tallest: CGFloat { 600 }

    var body: some View {
        let height = headHeight + rowsHeight
        VStack(spacing: 0) {
            top.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) { content() }
                        .padding(.vertical, 6)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowsHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .accessibilityIdentifier("Song options")
                .environment(\.showOption) { id in
                    withAnimation(.snappy(duration: 0.25)) { scroll.scrollTo(id, anchor: .top) }
                }
            }
            .buttonStyle(OptionRowStyle { action in
                chosen = action
                dismiss()
            })
            .toggleStyle(OptionToggleStyle())
            .labelStyle(OptionLabelStyle())
        }
        .font(.body)
        .foregroundStyle(Color.white)
        .tint(.white)
        .presentationDetents(height > Self.tallest ? [.height(Self.tallest), .large] : [.height(height > headHeight ? height : 420)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.sheet)
        .onDisappear {
            guard let chosen else { return }
            // Once the sheet is out of the way: what the row opens could not show over it.
            Task { @MainActor in chosen() }
        }
    }

    private var top: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let playlist = head.playlist {
                    PlaylistCover(items: playlist.items, cover: playlist.cover, size: 48)
                } else if let cover = head.cover {
                    Artwork(url: cover, size: 48, corner: 4, circle: head.circle)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(head.title).font(.body.weight(.medium)).lineLimit(1)
                    if !head.detail.isEmpty {
                        Text(head.detail).font(.footnote).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    if let note { Text(note).font(.caption).foregroundStyle(Color.secondary).lineLimit(1) }
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 16)
            .padding(.top, 28)
            .padding(.bottom, 14)
            Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
        }
    }
}

/// A row that closes its sheet and then acts.
private struct OptionRowStyle: PrimitiveButtonStyle {
    let choose: (@escaping @MainActor () -> Void) -> Void

    func makeBody(configuration: Configuration) -> some View {
        Button { choose { configuration.trigger() } } label: { configuration.label.optionRow() }
            .buttonStyle(.tap)
    }
}

/// A switch among the rows: a tick while it is on.
private struct OptionToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 8) {
                configuration.label
                Spacer(minLength: 0)
                if configuration.isOn { ChosenMark() }
            }
        }
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}

/// A grey icon, then the words.
private struct OptionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.icon.font(.title3).foregroundStyle(Color.secondary).frame(width: 26)
            configuration.title
        }
    }
}

private struct ChosenMark: View {
    var body: some View {
        Image(systemName: "checkmark").font(.body.bold()).foregroundStyle(Color.appAccent).accessibilityHidden(true)
    }
}

extension View {
    /// The width, height and tap area of a row in an `OptionSheet`.
    func optionRow() -> some View {
        multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
    }

    /// For a share row, which iOS opens over the sheet: it acts at once and leaves the sheet open.
    func optionShare() -> some View { buttonStyle(OptionShareStyle()) }

    /// A long press opens a sheet with these options (Spotify's); a tap stays the row's own.
    func holdOptions<Options: View>(_ head: OptionHead, @ViewBuilder _ options: @escaping () -> Options) -> some View {
        modifier(HeldSheet(head: head, options: options))
    }

    /// A long press opens a song's or list's own options.
    func holdOptions(_ item: MediaItem) -> some View { modifier(HeldItem(item: item)) }
}

private struct OptionShareStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.optionRow().opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A button that opens its options as a sheet: used like `Menu`.
struct OptionsButton<Options: View, Face: View>: View {
    let head: OptionHead
    @ViewBuilder let options: () -> Options
    @ViewBuilder let label: () -> Face
    @State private var open = false

    init(_ head: OptionHead, @ViewBuilder options: @escaping () -> Options, @ViewBuilder label: @escaping () -> Face) {
        self.head = head
        self.options = options
        self.label = label
    }

    init(_ title: String, @ViewBuilder options: @escaping () -> Options, @ViewBuilder label: @escaping () -> Face) {
        self.init(OptionHead(title), options: options, label: label)
    }

    var body: some View {
        Button { open = true } label: { label() }
            .buttonStyle(.tap)
            .sheet(isPresented: $open) { OptionSheet(head: head, content: options) }
    }
}

/// One of several choices, ticked: rows of an `OptionSheet`.
struct ChoiceRows<Value: Hashable>: View {
    let all: [Value]
    @Binding var picked: Value
    let name: (Value) -> String

    var body: some View {
        ForEach(all, id: \.self) { value in
            Button { picked = value } label: {
                HStack(spacing: 8) {
                    Text(name(value))
                    Spacer(minLength: 0)
                    if value == picked { ChosenMark() }
                }
            }
            .accessibilityAddTraits(value == picked ? .isSelected : [])
        }
    }
}

extension EnvironmentValues {
    /// Brings a row of the sheet to its top (`OptionMenu` as it opens).
    @Entry var showOption: (String) -> Void = { _ in }
}

/// A group among the rows: a tap opens its choices under it, in the same sheet.
struct OptionMenu<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: () -> Content
    @Environment(\.showOption) private var show
    @State private var open = false

    init(_ title: String, systemImage: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { open.toggle() }
                guard open else { return }
                // After its choices have a place in the list.
                Task { @MainActor in show(title) }
            } label: {
                HStack(spacing: 8) {
                    Label(title, systemImage: systemImage)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.footnote.bold()).foregroundStyle(Color.secondary)
                        .rotationEffect(.degrees(open ? 180 : 0)).accessibilityHidden(true)
                }
                .optionRow()
            }
            // Stays in the sheet.
            .buttonStyle(.tap)
            .accessibilityHint(open ? "Closes its choices" : "Shows its choices")
            if open { VStack(alignment: .leading, spacing: 0) { content() }.padding(.leading, 26) }
        }
        .id(title)
    }
}

private struct HeldItem: ViewModifier {
    let item: MediaItem
    @Environment(SongActions.self) private var actions

    func body(content: Content) -> some View {
        content.onHold { actions.options = item }
    }
}

private struct HeldSheet<Options: View>: ViewModifier {
    let head: OptionHead
    let options: () -> Options
    @State private var open = false

    func body(content: Content) -> some View {
        content.onHold { open = true }
            .sheet(isPresented: $open) { OptionSheet(head: head, content: options) }
    }
}

private extension View {
    func onHold(_ action: @escaping () -> Void) -> some View {
        gesture(HoldGesture(action: action))
            .accessibilityAction(named: "More options", action)
    }
}

/// A long press of UIKit's own. The button under the finger has the touch from the start, so the
/// hold runs beside it and, once it counts, cancels it and any scroll: letting go does nothing more.
private struct HoldGesture: UIGestureRecognizerRepresentable {
    let action: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = 0.4
        press.delegate = context.coordinator
        return press
    }

    func handleUIGestureRecognizerAction(_ press: UILongPressGestureRecognizer, context: Context) {
        guard press.state == .began else { return }
        for other in context.coordinator.beside.allObjects where other.isEnabled {
            other.isEnabled = false
            other.isEnabled = true
        }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        action()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let beside = NSHashTable<UIGestureRecognizer>.weakObjects()

        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            // Of two holds on one spot only one counts.
            guard !(other is UILongPressGestureRecognizer) else { return false }
            beside.add(other)
            return true
        }
    }
}
