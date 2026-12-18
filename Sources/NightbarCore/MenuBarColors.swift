import func Foundation.pow

/// An opaque sRGB color, each channel from 0 to 1.
struct SRGBColor: Equatable, Sendable {
    let red: Float
    let green: Float
    let blue: Float

    static let black = Self(red: 0, green: 0, blue: 0)
    static let white = Self(red: 1, green: 1, blue: 1)

    /// Keeps each channel between 0 and 1, and turns a channel that is not a number into 0.
    init(red: Float, green: Float, blue: Float) {
        self.red = Self.clamp(red)
        self.green = Self.clamp(green)
        self.blue = Self.clamp(blue)
    }

    /// How bright the color looks, from 0 to 1, as WCAG defines it: from the channels made linear
    /// again, as light adds up.
    var relativeLuminance: Double {
        0.2126 * Self.linear(red) + 0.7152 * Self.linear(green) + 0.0722 * Self.linear(blue)
    }

    /// How much two colors differ in brightness, as WCAG defines it: from 1 for the same
    /// brightness to 21 for black and white.
    func contrastRatio(to other: Self) -> Double {
        let luminance = relativeLuminance
        let otherLuminance = other.relativeLuminance
        return (max(luminance, otherLuminance) + 0.05) / (min(luminance, otherLuminance) + 0.05)
    }

    private static func clamp(_ channel: Float) -> Float {
        channel.isNaN ? 0 : min(max(channel, 0), 1)
    }

    private static func linear(_ channel: Float) -> Double {
        let value = Double(channel)
        return value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}

extension SRGBColor: Codable {
    private enum CodingKeys: CodingKey {
        case red, green, blue
    }

    /// Keeps the channels of a saved color between 0 and 1, as `init(red:green:blue:)` does.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            red: try container.decode(Float.self, forKey: .red),
            green: try container.decode(Float.self, forKey: .green),
            blue: try container.decode(Float.self, forKey: .blue)
        )
    }
}

/// A menu bar as macOS draws it, picked from the wallpaper: dark with white text, or light with
/// black text. Each has its own colors.
enum MenuBarAppearance: CaseIterable {
    case dark, light

    init(isDark: Bool) {
        self = isDark ? .dark : .light
    }

    var isDark: Bool { self == .dark }
}

/// The colors Nightbar draws a menu bar in: its background, and its text and icons.
struct MenuBarColors: Equatable, Codable, Sendable {
    /// Black with white text and icons, the colors Nightbar is named for.
    static let standard = Self(background: .black, text: nil)

    let background: SRGBColor
    /// Nil to take black or white, whichever stands out more against the background.
    let text: SRGBColor?

    /// The text color chosen, or else black or white, whichever has the higher contrast ratio
    /// against the background; white when both have the same.
    var effectiveText: SRGBColor {
        if let text { return text }
        return background.contrastRatio(to: .white) >= background.contrastRatio(to: .black) ? .white : .black
    }
}
