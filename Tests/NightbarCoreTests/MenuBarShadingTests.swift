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

    /// Over the wallpaper, white text stays white and the wallpaper up to its brightest turns
    /// black, whatever its colour. Black text turns white the same way.
    @Test(arguments: [MenuBarShading.darkMenuBar, .reducedTransparencyDarkMenuBar])
    func wallpaperBehindWhiteTextTurnsBlack(shading: MenuBarShading) {
        let remap = shading.remapOverWallpaper

        #expect(remap.input == .luminance)
        #expect(remap.apply(MenuBarShading.brightestWallpaperBehindWhiteText) == 0)
        #expect(abs(remap.apply(1) - 1) < 0.0001)
    }

    @Test(arguments: [MenuBarShading.lightMenuBar, .reducedTransparencyLightMenuBar])
    func wallpaperBehindBlackTextTurnsBlack(shading: MenuBarShading) {
        let remap = shading.remapOverWallpaper

        #expect(remap.input == .luminance)
        #expect(remap.apply(MenuBarShading.darkestWallpaperBehindBlackText) == 0)
        #expect(abs(remap.apply(0) - 1) < 0.0001)
    }

    /// While the menu bar slides in or out, the backing under it must turn black too.
    @Test(arguments: [
        MenuBarShading.darkMenuBar, .reducedTransparencyDarkMenuBar, .lightMenuBar, .reducedTransparencyLightMenuBar,
    ])
    func backingTurnsBlack(shading: MenuBarShading) {
        #expect(shading.remapOverWallpaper.apply(shading.backing) == 0)
        #expect(shading.remaps(rowCount: 4).allSatisfy { $0.apply(shading.backing) == 0 })
    }

    @Test func blackRemapTurnsEverythingBlack() {
        #expect(ColorRemap.black.matrix == [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 0])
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
