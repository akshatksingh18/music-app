/// Colours taken from artwork (Spotify's way): the dark shade an album, playlist or artist page
/// fades in from the top, and the brighter one the mini player and the player's cards are painted in.
public enum ArtworkTint {
    /// How bright the page tint is (relative luminance).
    static let luminance = 0.12
    /// How bright a painted card is, under white text.
    static let cardLuminance = 0.2
    /// A painted card for grey or black artwork: neutral grey, so the card still shows.
    public static let cardGrey = (red: 0.2, green: 0.2, blue: 0.2)

    /// A dark shade of the artwork's average colour (0–1 components), or nil for grey or
    /// near-black artwork, so that page stays plain black.
    public static func pageColor(red: Double, green: Double, blue: Double) -> (red: Double, green: Double, blue: Double)? {
        shade(red: red, green: green, blue: blue, luminance: luminance)
    }

    /// A card painted in the artwork's colour: a mid shade of it, grey for grey artwork.
    public static func cardColor(red: Double, green: Double, blue: Double) -> (red: Double, green: Double, blue: Double) {
        shade(red: red, green: green, blue: blue, luminance: cardLuminance) ?? cardGrey
    }

    static func shade(red: Double, green: Double, blue: Double, luminance: Double) -> (red: Double, green: Double, blue: Double)? {
        let color = [red, green, blue].map { Swift.min(Swift.max($0, 0), 1) }
        let spread = (color.max() ?? 0) - (color.min() ?? 0)
        let brightness = 0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2]
        guard spread >= 0.08, brightness >= 0.02 else { return nil }
        let shade = color.map { Swift.min($0 * luminance / brightness, 1) }
        return (shade[0], shade[1], shade[2])
    }
}
