/// The colour an album, playlist or artist page fades in from the top, after its artwork (Apple
/// Music's artwork-coloured pages, kept dark for the app's plain style).
public enum ArtworkTint {
    /// How bright the tint is (relative luminance).
    static let luminance = 0.12

    /// A dark shade of the artwork's average colour (0–1 components), or nil for grey or
    /// near-black artwork, so that page stays plain black.
    public static func pageColor(red: Double, green: Double, blue: Double) -> (red: Double, green: Double, blue: Double)? {
        let color = [red, green, blue].map { Swift.min(Swift.max($0, 0), 1) }
        let spread = (color.max() ?? 0) - (color.min() ?? 0)
        let brightness = 0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]
        guard spread >= 0.08, brightness >= 0.02 else { return nil }
        let shade = color.map { Swift.min($0 * luminance / brightness, 1) }
        return (shade[0], shade[1], shade[2])
    }
}
