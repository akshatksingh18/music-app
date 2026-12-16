import SwiftUI

/// The start of an artist's bio under their name; a tap opens all of it over the page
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
        .buttonStyle(.plain)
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
            .preferredColorScheme(.dark)
        }
    }
}
