import MusicCore
import SwiftUI

/// Create's card, over the page and above the player (Spotify's): a new playlist, a smart
/// playlist, a radio from several artists or an import. The tab bar's Create and Library's + open
/// it; a tap beside it closes it.
struct CreateCard: View {
    @Environment(AppScreens.self) private var screens

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.5).ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityLabel("Close")
                .accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 0) {
                row("New playlist", "Put songs together yourself", "music.note.list", .playlist)
                row("New smart playlist", "Rules pick the songs and keep it fresh", "wand.and.stars", .smartPlaylist)
                row("Radio from artists", "One radio from up to four of your artists", "dot.radiowaves.left.and.right", .radio)
                row("Import from Spotify or CSV", "Bring your playlists and likes here", "square.and.arrow.down", .importing)
            }
            .padding(.vertical, 8)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 20))
            .shadow(color: .black.opacity(0.5), radius: 16, y: 6)
            .padding(.horizontal, 8)
            .padding(.bottom, screens.dockHeight + 4)
        }
    }

    private func close() {
        withAnimation(.snappy(duration: 0.2)) { screens.showCreate = false }
    }

    private func row(_ title: String, _ detail: String, _ icon: String, _ making: AppScreens.Making) -> some View {
        Button {
            close()
            screens.making = making
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3).frame(width: 48, height: 48)
                    .background(Color.white.opacity(0.12), in: Circle()).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        // One name for VoiceOver and the screen test; the line under it is the hint.
        .accessibilityLabel(title)
        .accessibilityHint(detail)
    }
}

extension View {
    /// The question and sheets Create's choices open, from any tab.
    func createSheets() -> some View { modifier(CreateSheets()) }
}

private struct CreateSheets: ViewModifier {
    @Environment(AppScreens.self) private var screens
    @Environment(LibraryStore.self) private var library
    @State private var name = ""

    func body(content: Content) -> some View {
        content
            .alert("New playlist", isPresented: shows(.playlist)) {
                TextField("Name", text: $name)
                Button("Cancel", role: .cancel) { name = "" }
                Button("Create") {
                    let id = library.createPlaylist(named: name)
                    name = ""
                    screens.open(.localPlaylist(id))
                }
            }
            .sheet(isPresented: shows(.smartPlaylist)) { SmartPlaylistForm(smart: SmartPlaylist(name: "")) }
            .sheet(isPresented: shows(.radio)) { ArtistRadioView() }
            .sheet(isPresented: shows(.importing)) { SpotifyImportView() }
    }

    private func shows(_ kind: AppScreens.Making) -> Binding<Bool> {
        Binding(get: { screens.making == kind }, set: { if !$0, screens.making == kind { screens.making = nil } })
    }
}
