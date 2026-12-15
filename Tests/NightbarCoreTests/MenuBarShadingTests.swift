import Testing

@testable import NightbarCore

struct MenuBarShadingTests {
    /// A grey that fades from the top of the menu bar to the bottom, as macOS draws over windows below the backing.
    private let fadingShading = MenuBarShading(topBackground: 0.45, bottomBackground: 0.29, foreground: 0)

    @Test func picksShadingForMenuBarAppearance() {
        #expect(MenuBarShading.forMenuBar(isDark: true, isTransparencyReduced: false) == .darkMenuBar)
        #expect(MenuBarShading.forMenuBar(isDark: false, isTransparencyReduced: false) == .lightMenuBar)
    }

    @Test func picksSolidGreyShadingWhenTransparencyIsReduced() {
        #expect(MenuBarShading.forMenuBar(isDark: true, isTransparencyReduced: true) == .reducedTransparencyDarkMenuBar)
        #expect(
            MenuBarShading.forMenuBar(isDark: false, isTransparencyReduced: true) == .reducedTransparencyLightMenuBar)
    }

    @Test func reducedTransparencyGreyTurnsBlackAndTextWhite() {
        let remap = MenuBarShading.reducedTransparencyDarkMenuBar.remaps(rowCount: 1)[0]

        #expect(remap.apply(0.125) == 0)
        #expect(abs(remap.apply(1) - 1) < 0.0001)
    }

    @Test func backgroundFadesFromTopToBottom() {
        let shading = fadingShading

        #expect(shading.background(at: 0) == 0.45)
        #expect(abs(shading.background(at: 0.5) - 0.37) < 0.0001)
        #expect(shading.background(at: 1) == 0.29)
    }

    @Test func givesOneRemapPerRowForTheBackgroundAtItsMiddle() {
        let shading = fadingShading

        let remaps = shading.remaps(rowCount: 4)

        #expect(remaps.count == 4)
        #expect(remaps[0] == ColorRemap(background: shading.background(at: 0.125), foreground: 0))
        #expect(remaps[3] == ColorRemap(background: shading.background(at: 0.875), foreground: 0))
    }

    /// Read relative to its surroundings, the wallpaper reads as white and text as black, so the
    /// wallpaper turns black and text white.
    @Test func wallpaperReadRelativeToItsSurroundingsTurnsBlack() {
        let remap = MenuBarShading.remapOverWallpaper

        #expect(remap.apply(1) == 0)
        #expect(abs(remap.apply(0) - 1) < 0.0001)
    }

    /// Fine detail in the wallpaper reads a little darker than its blurred surroundings. It must
    /// still turn black rather than show through as grey.
    @Test func wallpaperDetailNearItsSurroundingsTurnsBlack() {
        let remap = MenuBarShading.remapOverWallpaper

        #expect(remap.apply(1 - MenuBarShading.wallpaperTolerance) == 0)
        #expect(remap.apply(0.8) > 0)
    }

    /// The contrast layer reads the menu bar over the wallpaper as grey, so colourful detail
    /// never shows in its own colour.
    @Test func greyMatrixTurnsColoursGrey() {
        let matrix = ColorRemap.inverse.greyMatrix
        let colour: [Float] = [0.9, 0.5, 0.1, 1]
        // The types are written out because, left to infer them, the compiler can run out of time
        // on slower machines such as the CI runner.
        let channels: [Float] = (0..<4).map { (row: Int) -> Float in
            (0..<4).reduce(matrix[row * 5 + 4]) { (sum: Float, column: Int) -> Float in
                sum + matrix[row * 5 + column] * colour[column]
            }
        }

        let brightness = zip(ColorRemap.luminanceWeights, colour).reduce(Float(0)) {
            (sum: Float, pair: (weight: Float, value: Float)) -> Float in sum + pair.weight * pair.value
        }
        #expect(channels[0] == channels[1] && channels[1] == channels[2])
        #expect(abs(channels[0] - (1 - brightness)) < 0.0001)
        #expect(channels[3] == 1)
    }

    /// While the menu bar slides in or out, the backing under it must turn black too. Read
    /// relative to its surroundings, it reads as white, like the wallpaper.
    @Test(arguments: [
        MenuBarShading.darkMenuBar, .reducedTransparencyDarkMenuBar, .lightMenuBar, .reducedTransparencyLightMenuBar,
    ])
    func backingTurnsBlack(shading: MenuBarShading) {
        #expect(shading.remaps(rowCount: 4).allSatisfy { $0.apply(shading.backing) == 0 })
    }

    @Test func blackRemapTurnsEverythingBlack() {
        #expect(
            ColorRemap.black.matrix(drawingIn: .blackAndWhite) == [
                0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0,
            ])
    }

    @Test func inverseRemapSwapsBlackAndWhite() {
        #expect(ColorRemap.inverse.apply(0) == 1)
        #expect(ColorRemap.inverse.apply(1) == 0)
        #expect(ColorRemap.inverse.apply(0.25) == 0.75)
    }

    @Test func darkMenuBarRowsShareOneRemap() {
        let remaps = MenuBarShading.darkMenuBar.remaps(rowCount: 24)

        #expect(Set(remaps.map(\.gain)).count == 1)
        #expect(Set(remaps.map(\.offset)).count == 1)
    }

    /// Greys of the battery icon, from 0 to 255, as macOS drew it with Reduce Transparency on in
    /// dark and in light mode: the solid part, the outline and the empty part.
    @Test(arguments: [(243, 19), (233, 33), (93, 162)])
    func reducedTransparencyIconsLookTheSameInDarkAndLightMode(dark: Float, light: Float) {
        let darkRemap = MenuBarShading.reducedTransparencyDarkMenuBar.remaps(rowCount: 1)[0]
        let lightRemap = MenuBarShading.reducedTransparencyLightMenuBar.remaps(rowCount: 1)[0]

        let shownInDarkMode = darkRemap.apply(dark / 255)
        let shownInLightMode = lightRemap.apply(light / 255)

        #expect(abs(shownInDarkMode - shownInLightMode) < 0.07)
    }
}
