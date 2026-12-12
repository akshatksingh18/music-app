import SwiftUI

/// The search field inside a list (liked songs, a playlist, downloads, an album page), with Clear.
struct FindField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
            TextField(prompt, text: $text)
                .autocorrectionDisabled()
                .submitLabel(.search)
            if !text.isEmpty {
                Button("Clear", systemImage: "xmark.circle.fill") { text = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
    }
}

/// "Show all N" under a shortened list.
struct ShowAllButton: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button("Show all \(count)", action: action)
            .font(.subheadline)
            .padding(.vertical, 8)
    }
}

extension Int {
    /// A change in percent as "▲ 12%" or "▼ 5%".
    var changeLabel: String { self >= 0 ? "▲ \(self)%" : "▼ \(-self)%" }
}
