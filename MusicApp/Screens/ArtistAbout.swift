import MusicCore
import SwiftUI

/// An artist's picture with their name and audience over it, and the start of their bio (Spotify's
/// About card).
struct ArtistAboutCard<Actions: View>: View {
    let name: String
    let detail: String
    let about: String
    let thumbnail: URL?
    /// Over the picture's top, as in the player.
    var heading: String?
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ArtworkFill(url: MediaItem(kind: .artist, title: "", thumbnail: thumbnail).artwork(size: 900))
                .frame(height: 240)
                .overlay {
                    LinearGradient(colors: [.black.opacity(heading == nil ? 0 : 0.5), .clear, .black.opacity(0.45)],
                                   startPoint: .top, endPoint: .bottom)
                }
                .overlay(alignment: .topLeading) {
                    if let heading { Text(heading).font(.headline).padding(16) }
                }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name).font(.headline).lineLimit(1)
                        if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    actions()
                }
                if !about.isEmpty { ArtistAbout(name: name, about: about) }
            }
            .padding(16)
        }
        .background(Color.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

extension ArtistAboutCard where Actions == EmptyView {
    init(name: String, detail: String, about: String, thumbnail: URL?) {
        self.init(name: name, detail: detail, about: about, thumbnail: thumbnail, heading: nil) { EmptyView() }
    }
}

/// The start of an artist's bio; a tap opens all of it over the page
/// (Plexamp's bio popup). The bio comes with the artist page YouTube Music already sends.
struct ArtistAbout: View {
    let name: String
    let about: String
    @State private var showAll = false

    var body: some View {
        Button { showAll = true } label: {
            Text(about)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.tap)
        .accessibilityLabel("About \(name)")
        .accessibilityHint("Shows the whole bio")
        .sheet(isPresented: $showAll) {
            NavigationStack {
                ScrollView {
                    Text(about).frame(maxWidth: .infinity, alignment: .leading).padding(20).textSelection(.enabled)
                }
                .navigationTitle("About \(name)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { showAll = false } }
                }
            }
            .presentationDetents([.medium, .large])
            .presentationBackground(Color.sheet)
            .preferredColorScheme(.dark)
        }
    }
}
