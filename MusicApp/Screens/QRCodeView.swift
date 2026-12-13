import CoreImage.CIFilterBuiltins
import MusicCore
import SwiftUI

/// A song's, list's or artist's link as a QR code (Spotify codes' idea), made on the phone: a
/// friend's camera opens it in YouTube Music. Shares the code as an image.
struct QRCodeView: View {
    let item: MediaItem

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            if let link = item.shareLink, let image = Self.code(for: link.absoluteString) {
                VStack(spacing: 14) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 260)
                        .padding(16)
                        .background(.white, in: .rect(cornerRadius: 16))
                        .accessibilityLabel("QR code for \(item.title)")
                    VStack(spacing: 4) {
                        Text(item.title).font(.headline).lineLimit(2).multilineTextAlignment(.center)
                        if !item.artist.isEmpty || !item.subtitle.isEmpty {
                            Text(item.artist.isEmpty ? item.subtitle : item.artist)
                                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                Text("Point a camera at the code to open it in YouTube Music.")
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                ShareLink(item: Image(uiImage: image), preview: SharePreview(item.title, image: Image(uiImage: image))) {
                    Label("Share code", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            } else {
                ContentUnavailableView("No link to share", systemImage: "qrcode")
            }
            Spacer()
        }
        .padding(24)
        .navigationTitle("QR code")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The text as a sharp QR code image (each module 10 points), or nil if it cannot be made.
    static func code(for text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}
