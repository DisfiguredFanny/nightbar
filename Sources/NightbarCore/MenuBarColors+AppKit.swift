import AppKit

extension SRGBColor {
    /// The color as it looks in sRGB, or nil for a color AppKit cannot show in it, such as a
    /// pattern.
    init?(_ color: NSColor) {
        guard let color = color.usingColorSpace(.sRGB) else { return nil }
        self.init(
            red: Float(color.redComponent), green: Float(color.greenComponent), blue: Float(color.blueComponent))
    }

    /// The color for AppKit to draw, which matches it to each screen's colors.
    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: 1)
    }

    /// Red, green and blue in `colorSpace`, as a screen in it shows the color. Black and white
    /// stay exactly 0 and 1. In a color space that is not RGB the channels stay as they are.
    func components(in colorSpace: NSColorSpace) -> SIMD3<Float> {
        if self == .black { return .zero }
        if self == .white { return .one }
        guard colorSpace.colorSpaceModel == .rgb, let color = nsColor.usingColorSpace(colorSpace) else {
            return SIMD3(red, green, blue)
        }
        return SIMD3(Float(color.redComponent), Float(color.greenComponent), Float(color.blueComponent))
    }
}

extension MenuBarColors {
    /// The palette that draws these colors on a screen in `colorSpace`. The contrast layer
    /// remaps what the screen shows, so its colors are the screen's own, not sRGB.
    func palette(in colorSpace: NSColorSpace) -> ColorRemap.Palette {
        ColorRemap.Palette(
            background: background.components(in: colorSpace), text: effectiveText.components(in: colorSpace))
    }
}
