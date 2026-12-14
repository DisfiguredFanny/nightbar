import AppKit
import Testing

@testable import NightbarCore

@MainActor
struct ScreenOverlayTests {
    @Test func stripSitsBelowMenuBarUnderbelly() {
        let underbellyLevel = Int(CGWindowLevelForKey(.desktopIconWindow)) + 1

        #expect(ScreenOverlay.stripLevel.rawValue < underbellyLevel)
    }

    @Test func contrastLayerSitsAboveMenuBarIconsAndBelowMenus() {
        #expect(ScreenOverlay.contrastLevel > .statusBar)
        #expect(ScreenOverlay.contrastLevel < .popUpMenu)
    }

    /// Transient windows only appear once a swipe ends, so windows of Spaces not shown stay
    /// stationary. Mission Control only hides transient windows.
    @Test func windowsAreTransientOnlyOnTheActiveSpace() {
        #expect(!ScreenOverlay.inactiveSpaceBehavior.contains(.transient))
        #expect(ScreenOverlay.inactiveSpaceBehavior.contains(.stationary))
        #expect(ScreenOverlay.activeSpaceBehavior.contains(.transient))
    }

    @Test(arguments: [MenuBarShading.darkMenuBar, .lightMenuBar])
    func desktopRemapsMenuBarAsIs(shading: MenuBarShading) {
        let look = ScreenOverlay.Look.needed(
            showsFullScreenApp: false, isRevealed: false, shading: shading, rowCount: 4)

        #expect(
            look == ScreenOverlay.Look(backing: shading.backing, reading: .asIs, remaps: shading.remaps(rowCount: 4)))
    }

    /// The backing and the contrast layer would cover the top of the app.
    @Test func fullScreenAppHidesLookUntilMenuBarIsPulledDown() {
        let look = ScreenOverlay.Look.needed(
            showsFullScreenApp: true, isRevealed: false, shading: .darkMenuBar, rowCount: 4)

        #expect(look == nil)
    }

    @Test(arguments: [MenuBarShading.darkMenuBar, .lightMenuBar])
    func menuBarPulledDownOverFullScreenAppIsReadRelativeToWallpaper(shading: MenuBarShading) {
        let look = ScreenOverlay.Look.needed(showsFullScreenApp: true, isRevealed: true, shading: shading, rowCount: 4)

        #expect(
            look
                == ScreenOverlay.Look(
                    backing: shading.backing, reading: .relativeToSurroundings(isTextWhite: shading.isTextWhite),
                    remaps: Array(repeating: MenuBarShading.remapOverWallpaper, count: 4)))
    }
}
