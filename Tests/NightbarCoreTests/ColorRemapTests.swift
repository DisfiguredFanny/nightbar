import Testing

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

    @Test func luminanceMatrixMixesChannelsIntoOneBrightness() {
        let remap = ColorRemap(gain: 2, offset: -1, input: .luminance)
        let (red, green, blue) = (2 * Float(0.2126), 2 * Float(0.7152), 2 * Float(0.0722))

        #expect(
            remap.matrix == [
                red, green, blue, 0, -1,
                red, green, blue, 0, -1,
                red, green, blue, 0, -1,
                0, 0, 0, 1, 0,
            ])
    }

    @Test func matrixAppliesRemapToColourChannelsAndKeepsAlpha() {
        let remap = ColorRemap(gain: -2, offset: 1)

        #expect(
            remap.matrix == [
                -2, 0, 0, 0, 1,
                0, -2, 0, 0, 1,
                0, 0, -2, 0, 1,
                0, 0, 0, 1, 0,
            ])
    }
}
