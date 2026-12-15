import AppKit

extension RGBColour {
    /// The colour as it looks in sRGB, or nil for a colour AppKit cannot show in it, such as a
    /// pattern.
    init?(_ colour: NSColor) {
        guard let colour = colour.usingColorSpace(.sRGB) else { return nil }
        self.init(
            red: Float(colour.redComponent), green: Float(colour.greenComponent), blue: Float(colour.blueComponent))
    }

    /// The colour for AppKit to draw, which matches it to each screen's colours.
    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: 1)
    }

    /// Red, green and blue in `colourSpace`, as a screen in it shows the colour. Black and white
    /// stay exactly 0 and 1. In a colour space that is not RGB the channels stay as they are.
    func components(in colourSpace: NSColorSpace) -> SIMD3<Float> {
        if self == .black { return .zero }
        if self == .white { return .one }
        guard colourSpace.colorSpaceModel == .rgb, let colour = nsColor.usingColorSpace(colourSpace) else {
            return SIMD3(red, green, blue)
        }
        return SIMD3(Float(colour.redComponent), Float(colour.greenComponent), Float(colour.blueComponent))
    }
}

extension MenuBarColours {
    /// The palette that draws these colours on a screen in `colourSpace`. The contrast layer
    /// remaps what the screen shows, so its colours are the screen's own, not sRGB.
    func palette(in colourSpace: NSColorSpace) -> ColorRemap.Palette {
        ColorRemap.Palette(
            background: background.components(in: colourSpace), text: effectiveText.components(in: colourSpace))
    }
}
