import MusicCore
import SwiftUI

/// A row's ellipsis opens the same actions as long press, with room for explanations.
struct SongMoreButton: View {
    let item: MediaItem
    @Environment(SongActions.self) private var actions

    var body: some View {
        Group {
            if item.isTrack {
                Button { actions.options = item } label: { icon }
                    .buttonStyle(.tap)
            } else {
                Menu { ItemActions(item: item) } label: { icon }.tint(.primary)
            }
        }
        .accessibilityLabel("More for \(item.title)")
    }

    private var icon: some View {
        Image(systemName: "ellipsis").foregroundStyle(.secondary)
            .frame(width: 44, height: 44).contentShape(Rectangle())
    }
}

struct SongOptions<Extra: View>: View {
    let item: MediaItem
    @ViewBuilder var extra: () -> Extra
    @Environment(\.dismiss) private var dismiss
    @Environment(LibraryStore.self) private var library
    @State private var editing = false

    var body: some View {
        if editing {
            SaveSongView(item: item)
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 48, corner: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(.body.weight(.medium)).lineLimit(1)
                        Text([item.artist, item.album].filter { !$0.isEmpty }.joined(separator: " • "))
                            .font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        if let line = PlayCount(of: item.videoId, in: library.library.history).line(now: Date()) {
                            Text(line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 16)
                .padding(.top, 28)
                .padding(.bottom, 14)
                Rectangle().fill(Color.white.opacity(0.1)).frame(height: 1)
                List {
                    Group {
                        ItemActions(item: item, editLists: { editing = true }, finish: { dismiss() })
                        extra()
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                    .listSectionSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
                }
                .environment(\.optionRows, true)
                .environment(\.defaultMinListRowHeight, 54)
                .labelStyle(OptionLabelStyle())
                .listStyle(.plain)
                .listSectionSpacing(0)
                .scrollContentBackground(.hidden)
                .contentMargins(.vertical, 6, for: .scrollContent)
                .tint(.primary)
                .accessibilityIdentifier("Song options")
            }
            .presentationDetents([.fraction(0.72), .large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.sheet)
        }
    }
}

/// A flat row of the song menu (Spotify's): a grey icon, then the words.
private struct OptionLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 16) {
            configuration.icon.font(.title3).foregroundStyle(Color.secondary).frame(width: 26)
            configuration.title
            Spacer(minLength: 0)
        }
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}

extension EnvironmentValues {
    /// True inside the song options sheet, where each action is a list row.
    @Entry var optionRows = false
}

/// A submenu among a song's actions. In the options sheet it is a row, and a list gives a menu
/// only its words to tap, so the label fills the row there.
struct OptionMenu<Content: View>: View {
    let title: String
    let systemImage: String
    @ViewBuilder let content: () -> Content
    @Environment(\.optionRows) private var isRow

    init(_ title: String, systemImage: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.systemImage = systemImage
        self.content = content
    }

    var body: some View {
        if isRow {
            Menu(content: content) {
                Label(title, systemImage: systemImage)
                    .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
        } else {
            Menu(title, systemImage: systemImage, content: content)
        }
    }
}
