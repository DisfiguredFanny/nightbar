/// The color Nightbar draws behind the Dock's glass (see `DockBackdrop`), and how much of the
/// Dock's own look shows through it.
struct DockColors: Equatable, Sendable {
    /// The menu bar's background color, fully opaque.
    static let standard = Self(color: nil, opacity: 1)

    /// Nil to take the background color of the menu bar macOS draws now.
    let color: SRGBColor?
    /// From 0, which leaves the Dock as macOS draws it, to 1, which gives the Dock the color in
    /// full.
    let opacity: Float

    /// How much of the Dock's own look shows through, from 0 to 1: the opposite of `opacity`.
    var transparency: Float {
        1 - opacity
    }

    /// Keeps the opacity between 0 and 1, and turns one that is not a number into 1.
    init(color: SRGBColor?, opacity: Float) {
        self.color = color
        self.opacity = opacity.isNaN ? 1 : min(max(opacity, 0), 1)
    }

    /// The color behind the Dock when the menu bar's background is `menuBarBackground`.
    func effectiveColor(menuBarBackground: SRGBColor) -> SRGBColor {
        color ?? menuBarBackground
    }
}

extension DockColors: Codable {
    private enum CodingKeys: CodingKey {
        case color, opacity
    }

    /// Keeps the opacity of saved colors between 0 and 1, as `init(color:opacity:)` does.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            color: try container.decodeIfPresent(SRGBColor.self, forKey: .color),
            opacity: try container.decode(Float.self, forKey: .opacity))
    }
}
