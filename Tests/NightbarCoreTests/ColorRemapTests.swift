import Testing
import simd

@testable import NightbarCore

struct ColorRemapTests {
    private let tolerance = ColorRemap.backgroundTolerance

    @Test(arguments: [(Float(0), Float(0.9)), (0.45, 0), (0.29, 0)])
    func turnsBackgroundBlackAndForegroundWhite(background: Float, foreground: Float) {
        let remap = ColorRemap(background: background, foreground: foreground)

        #expect(remap.apply(background) == 0)
        #expect(abs(remap.apply(foreground) - 1) < 0.0001)
    }

    /// A part drawn at some strength between background and foreground keeps that strength, less
    /// the share near the background that turns black.
    @Test(arguments: [Float(0.1), 0.27, 0.3, 0.5, 0.75])
    func keepsPartStrength(strength: Float) {
        for (background, foreground): (Float, Float) in [(0, 0.9), (0.45, 0), (0.29, 0)] {
            let remap = ColorRemap(background: background, foreground: foreground)
            let value = background + strength * (foreground - background)

            #expect(abs(remap.apply(value) - (strength - tolerance) / (1 - tolerance)) < 0.0001)
        }
    }

    @Test func turnsValuesNearTheBackgroundBlack() {
        let remap = ColorRemap(background: 0.45, foreground: 0)

        #expect(remap.apply(0.45 * (1 - tolerance)) == 0)
        #expect(remap.apply(0.5) == 0)
    }

    @Test func matrixAppliesRemapToColorChannelsAndKeepsAlpha() {
        let remap = ColorRemap(gain: -2, offset: 1)

        #expect(
            remap.matrix(drawingIn: .blackAndWhite) == [
                -2, 0, 0, 0, 1,
                0, -2, 0, 0, 1,
                0, 0, -2, 0, 1,
                0, 0, 0, 1, 0,
            ])
    }

    /// What the remap turns black takes the background color, what it turns white the text
    /// color, and a faint part of an icon the matching mix of the two. Where the background is
    /// neither 0 nor 1 the tolerance gives way, so the background comes out exactly, not past it.
    @Test(arguments: [Float(0), 0.3, 1])
    func paletteDrawsBlackAsBackgroundAndWhiteAsText(strength: Float) {
        let remap = ColorRemap(background: 0, foreground: 0.9)
        let palette = ColorRemap.Palette(background: SIMD3(0.1, 0.2, 0.6), text: SIMD3(1, 0.9, 0))

        let drawn = ColorRemap.filter(SIMD3(repeating: strength * 0.9), through: remap.matrix(drawingIn: palette))

        let expected = palette.background + strength * (palette.text - palette.background)
        #expect(simd_distance(drawn, expected) < 0.0001)
    }

    /// Core Animation keeps only the result between 0 and 1, so where the background color is 0
    /// or 1 a background a little off the expected one still comes out exactly in it.
    @Test func backgroundToleranceHoldsInChannelsAtZeroOrOne() {
        let remap = ColorRemap(background: 0, foreground: 0.9)
        let palette = ColorRemap.Palette(background: SIMD3(0, 1, 0), text: SIMD3(1, 0, 1))

        let drawn = ColorRemap.filter(SIMD3(repeating: 0.9 * tolerance / 2), through: remap.matrix(drawingIn: palette))

        #expect(drawn == palette.background)
    }
}
