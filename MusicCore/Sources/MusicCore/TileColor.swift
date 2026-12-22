import Foundation

/// The vivid colours of tiles, posters, cards and page tops: a hue taken from the artwork, or one
/// kept for the name when the artwork is grey, painted at one strength white text reads on.
public enum TileColor {
    /// Painted strength (HSL).
    static let saturation = 0.76
    static let lightness = 0.36
    /// White text on a painted colour always has at least this contrast; yellows and greens are
    /// darkened to reach it.
    static let contrast = 4.5
    /// Hues for grey artwork, picked by name.
    static let hues: [Double] = [192, 8, 150, 345, 250, 28, 205, 335, 20, 300, 168, 214]

    /// The hue (degrees) that covers most of an image, given as RGBA bytes: greys count for
    /// nothing and strong colours most, so a small bright subject on black still sets it. Nil for
    /// grey artwork.
    public static func hue(rgba: [UInt8]) -> Double? {
        let bins = 24
        var weights = [Double](repeating: 0, count: bins)
        var across = weights, up = weights
        var total = 0.0
        for start in stride(from: 0, to: rgba.count - rgba.count % 4, by: 4) {
            let red = Double(rgba[start]) / 255, green = Double(rgba[start + 1]) / 255, blue = Double(rgba[start + 2]) / 255
            let strongest = max(red, green, blue), spread = strongest - min(red, green, blue)
            guard spread >= 0.08 else { continue }
            let degrees: Double
            if strongest == red {
                degrees = 60 * (green - blue) / spread
            } else if strongest == green {
                degrees = 60 * (blue - red) / spread + 120
            } else {
                degrees = 60 * (red - green) / spread + 240
            }
            let hue = wrapped(degrees)
            let bin = min(Int(hue / 360 * Double(bins)), bins - 1)
            weights[bin] += spread
            across[bin] += spread * cos(hue * .pi / 180)
            up[bin] += spread * sin(hue * .pi / 180)
            total += spread
        }
        guard total / Double(max(rgba.count / 4, 1)) >= 0.02 else { return nil }
        // Neighbouring bins count together, so a colour on a bin's edge is not split in two.
        func around(_ values: [Double], _ bin: Int) -> Double {
            values[(bin + bins - 1) % bins] + values[bin] + values[(bin + 1) % bins]
        }
        let best = (0..<bins).max { around(weights, $0) < around(weights, $1) } ?? 0
        return wrapped(atan2(around(up, best), around(across, best)) * 180 / .pi)
    }

    /// The hue of one colour given as 0xAARRGGBB, nil for grey.
    public static func hue(argb: UInt32) -> Double? {
        hue(rgba: [UInt8(argb >> 16 & 0xFF), UInt8(argb >> 8 & 0xFF), UInt8(argb & 0xFF), 255])
    }

    /// The hue kept for a name, the same every launch.
    public static func hue(for name: String) -> Double {
        hues[HomeTiles.band(for: name, palette: hues.count)]
    }

    /// The painted colour of a hue (0–1 components), `darker` taking off lightness.
    public static func paint(_ hue: Double, darker: Double = 0) -> (red: Double, green: Double, blue: Double) {
        var lightness = Self.lightness - darker
        var color = rgb(wrapped(hue), lightness)
        while 1.05 / (luminance(color) + 0.05) < contrast, lightness > 0.05 {
            lightness -= 0.01
            color = rgb(wrapped(hue), lightness)
        }
        return color
    }

    private static func wrapped(_ degrees: Double) -> Double {
        let rest = degrees.truncatingRemainder(dividingBy: 360)
        return rest < 0 ? rest + 360 : rest
    }

    private static func rgb(_ hue: Double, _ lightness: Double) -> (red: Double, green: Double, blue: Double) {
        func part(_ offset: Double) -> Double {
            let place = (offset + hue / 30).truncatingRemainder(dividingBy: 12)
            let reach = saturation * min(lightness, 1 - lightness)
            return lightness - reach * max(-1, min(place - 3, 9 - place, 1))
        }
        return (part(0), part(8), part(4))
    }

    /// Relative luminance (WCAG).
    static func luminance(_ color: (red: Double, green: Double, blue: Double)) -> Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }
}
