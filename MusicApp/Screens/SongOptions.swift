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
    @State private var editing = false

    var body: some View {
        if editing {
            SaveSongView(item: item)
        } else {
            NavigationStack {
                List {
                    HStack(spacing: 12) {
                        Artwork(url: item.thumbnail, size: 56, corner: 6)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.title).font(.headline)
                            Text(item.artist).foregroundStyle(.secondary)
                        }
                    }
                    ItemActions(item: item, editLists: { editing = true }, finish: { dismiss() })
                    extra()
                }
                .environment(\.optionRows, true)
                .listStyle(.insetGrouped)
                .tint(.primary)
                .navigationTitle("Song options")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
            }
        }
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
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        } else {
            Menu(title, systemImage: systemImage, content: content)
        }
    }
}
