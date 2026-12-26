import MusicCore
import SwiftUI

/// Create → Radio from artists: up to four artists with songs on the phone, one radio from all.
struct ArtistRadioView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @Environment(\.dismiss) private var dismiss
    @State private var artists: [MediaItem] = []
    @State private var picked: [String] = []
    @State private var find = ""

    var body: some View {
        let shown = artists.matching(find)
        let full = picked.count >= LocalLibrary.radioArtistLimit
        NavigationStack {
            List {
                PageRows {
                    FindField(prompt: "Find an artist", text: $find).padding(.vertical, 8)
                    ForEach(shown) { artist in
                        row(artist.title, artist.thumbnail, on: picked.contains(artist.title))
                            .disabled(full && !picked.contains(artist.title))
                    }
                    if shown.isEmpty {
                        Text(artists.isEmpty ? "Like or play some songs first; their artists show here." : "No artists match.")
                            .foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                }
            }
            .listStyle(.plain)
            .appPage()
            .scrollDismissesKeyboard(.immediately)
            .safeAreaInset(edge: .bottom) {
                Button(picked.isEmpty ? "Pick up to four artists" : "Start radio") { start() }
                    .mainButton()
                    .controlSize(.large)
                    .disabled(picked.isEmpty)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                    .background(Color.appPage)
            }
            .navigationTitle("Radio from artists")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
        .sensoryFeedback(.selection, trigger: picked)
        .onAppear { artists = library.library.radioArtists() }
    }

    private func row(_ name: String, _ picture: URL?, on: Bool) -> some View {
        Button {
            if on { picked.removeAll { $0 == name } } else { picked.append(name) }
        } label: {
            HStack(spacing: 12) {
                Artwork(url: picture, size: 48, corner: 24, circle: true)
                Text(name).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(on ? Color.appAccent : Color.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func start() {
        music.startRadio(from: library.library.radioSeeds(artists: picked), name: "Radio: " + picked.joined(separator: ", "))
        dismiss()
    }
}
