import Testing
import simd

@testable import NightbarCore

struct ColorRemapRowTests {
    private static let wallpaper = SIMD3<Float>(0.55, 0.25, 0.75)

    /// Read as it is, a color goes straight to the row's remap, so it keeps its hue.
    @Test func readingAsIsKeepsTheColor() {
        let row = ColorRemapRow(reading: .asIs, remap: .unchanged, palette: .blackAndWhite)

        let shown = row.shown(Self.wallpaper, surroundings: .zero)

        #expect(simd_distance(shown, Self.wallpaper) < 0.0001)
    }

    /// Read relative to its surroundings, the wallpaper reads as white, text drawn as a share of
    /// it as that share of the way to black, and nothing keeps its color.
    @Test(arguments: [true, false], [Float(0), 0.3, 1])
    func readsTextAsAShareOfItsSurroundings(isTextWhite: Bool, strength: Float) {
        let text = SIMD3<Float>(repeating: isTextWhite ? 1 : 0)
        let point = Self.wallpaper + (text - Self.wallpaper) * strength

        let row = ColorRemapRow(
            reading: .relativeToSurroundings(isTextWhite: isTextWhite), remap: .unchanged, palette: .blackAndWhite)

        let shown = row.shown(point, surroundings: Self.wallpaper)

        #expect(simd_distance(shown, SIMD3(repeating: 1 - strength)) < 0.0001)
    }

    /// Where a sliding menu bar does not cover yet, the backing shows: it reads as white, which
    /// the remap over the wallpaper draws in the background color.
    @Test(arguments: [MenuBarShading.darkMenuBar, .lightMenuBar])
    func backingShowsInTheBackgroundColor(shading: MenuBarShading) {
        let backing = SIMD3<Float>(repeating: shading.backing)
        let palette = ColorRemap.Palette(background: SIMD3(0.1, 0.2, 0.6), text: SIMD3(1, 0.9, 0))

        let row = ColorRemapRow(
            reading: .relativeToSurroundings(isTextWhite: shading.isTextWhite),
            remap: MenuBarShading.remapOverWallpaper, palette: palette)

        let shown = row.shown(backing, surroundings: backing)

        #expect(simd_distance(shown, palette.background) < 0.0001)
    }
}
