import AppKit
import Testing

@testable import NightbarCore

@MainActor
struct OverlayLookTests {
    private static let rowCount = 4
    private static let black = Array(repeating: ColorRemap.black, count: rowCount)
    private static let dark = MenuBarShading.darkMenuBar
    private static let light = MenuBarShading.lightMenuBar
    /// The first step of every switch: the contrast layer turns everything black.
    private static let coverStep: [OverlayLook.Change] = [.contrastRemaps(black), .contrastLayerHidden(false)]
    private static let red = MenuBarColors(background: SRGBColor(red: 0.6, green: 0, blue: 0), text: nil)

    private let surface = RecordingSurface()
    private let frames = SteppedFrames()

    private func makeLook(kind: SpaceKind = .desktop, rowCount: Int? = rowCount) -> OverlayLook {
        OverlayLook(
            kind: kind, contrastRowCount: rowCount, shading: Self.dark, colors: .standard, colorSpace: .sRGB,
            surface: surface, frames: frames)
    }

    private static func remaps(_ shading: MenuBarShading) -> [ColorRemap] {
        shading.remaps(rowCount: rowCount)
    }

    /// Shows the frames for the two steps after the first, and checks no switch waits after them.
    private func finishSwitch() async {
        await frames.showFrames()
        await frames.showFrames()
        #expect(!frames.isWaiting)
    }

    // MARK: - Drawing at once

    @Test func desktopDrawsLookColorsAndCornersAtOnce() async {
        _ = makeLook(kind: .desktop)

        #expect(
            surface.takeChanges() == [
                .backingGrey(Self.dark.backing), .contrastReading(.asIs), .contrastRemaps(Self.remaps(Self.dark)),
                .backingHidden(false), .contrastLayerHidden(false), .contrastPalette(.blackAndWhite),
                .background(.black), .cornersHidden(false),
            ])
        await runSwitches()
        #expect(surface.takeChanges().isEmpty)
        #expect(!frames.isWaiting)
    }

    /// The backing and the contrast layer would cover the top of the app.
    @Test func fullScreenSpaceHidesLookAtOnce() async {
        _ = makeLook(kind: .fullScreen)

        #expect(
            surface.takeChanges() == [
                .backingHidden(true), .contrastLayerHidden(true), .contrastPalette(.blackAndWhite),
                .background(.black), .cornersHidden(false),
            ])
        await runSwitches()
        #expect(!frames.isWaiting)
    }

    @Test func screenWithoutContrastLayerHasNoLook() async {
        let look = makeLook(rowCount: nil)
        look.setShading(Self.light)
        look.setCoveredByFullScreenApp(true)
        look.setMenuBarRevealed(true)
        await runSwitches()

        #expect(surface.takeChanges() == [.background(.black), .cornersHidden(false), .cornersHidden(true)])
        #expect(!frames.isWaiting)
    }

    /// The palette does not change the backing, so the colors need no steps.
    @Test func colorsTakeEffectAtOnce() async {
        let look = makeLook()
        _ = surface.takeChanges()

        look.setColors(Self.red)
        look.setColors(Self.red)

        #expect(
            surface.takeChanges() == [.contrastPalette(Self.red.palette(in: .sRGB)), .background(Self.red.background)])
        await runSwitches()
        #expect(!frames.isWaiting)
    }

    // MARK: - Switching in steps

    @Test func switchChangesOneWindowPerStep() async {
        let look = makeLook()
        _ = surface.takeChanges()

        look.setShading(Self.light)
        await runSwitches()
        #expect(surface.takeChanges() == Self.coverStep)

        await frames.showFrames()
        #expect(surface.takeChanges() == [.backingGrey(Self.light.backing), .backingHidden(false)])

        await frames.showFrames()
        #expect(surface.takeChanges() == [.contrastReading(.asIs), .contrastRemaps(Self.remaps(Self.light))])
        #expect(!frames.isWaiting)
    }

    @Test func newSwitchTakesOverMidway() async {
        let look = makeLook()
        look.setShading(Self.light)
        await runSwitches()
        await frames.showFrames()
        _ = surface.takeChanges()

        look.setShading(Self.dark)
        await runSwitches()
        #expect(surface.takeChanges() == Self.coverStep)

        await frames.showFrames()
        #expect(surface.takeChanges() == [.backingGrey(Self.dark.backing), .backingHidden(false)])

        await frames.showFrames()
        #expect(surface.takeChanges() == [.contrastReading(.asIs), .contrastRemaps(Self.remaps(Self.dark))])
        #expect(!frames.isWaiting)
    }

    @Test func switchReplacedBeforeItStartedDoesNothing() async {
        let look = makeLook()
        _ = surface.takeChanges()

        look.setShading(Self.light)
        look.setShading(Self.dark)
        await runSwitches()
        #expect(surface.takeChanges() == Self.coverStep)

        await finishSwitch()
        #expect(
            surface.takeChanges() == [
                .backingGrey(Self.dark.backing), .backingHidden(false), .contrastReading(.asIs),
                .contrastRemaps(Self.remaps(Self.dark)),
            ])
    }

    @Test func menuBarPulledDownAgainQuicklyEndsRevealed() async {
        let look = makeLook(kind: .fullScreen)
        look.setMenuBarRevealed(true)
        await runSwitches()
        look.setMenuBarRevealed(false)
        await runSwitches()
        look.setMenuBarRevealed(true)
        await runSwitches()

        await finishSwitch()
        #expect(
            surface.shown
                == RecordingSurface.Shown(
                    remaps: Array(repeating: MenuBarShading.remapOverWallpaper, count: Self.rowCount),
                    reading: .relativeToSurroundings(isTextWhite: Self.dark.isTextWhite),
                    backingGrey: Self.dark.backing))
    }

    @Test func colorsChangedMidwayAreKept() async {
        let look = makeLook()
        look.setShading(Self.light)
        await runSwitches()

        look.setColors(Self.red)
        await finishSwitch()

        #expect(
            surface.shown
                == RecordingSurface.Shown(
                    remaps: Self.remaps(Self.light), palette: Self.red.palette(in: .sRGB),
                    backingGrey: Self.light.backing, background: Self.red.background))
    }

    // MARK: - Covered by a full-screen app

    /// The corners would cover the top of the app, and so would the backing and the contrast
    /// layer.
    @Test func cornersHideAtOnceWhileCoveredAndShowAgain() async {
        let look = makeLook()
        _ = surface.takeChanges()

        look.setCoveredByFullScreenApp(true)
        #expect(surface.takeChanges() == [.cornersHidden(true)])
        await runSwitches()
        await finishSwitch()
        #expect(surface.shown.isBackingHidden && surface.shown.isContrastLayerHidden)
        _ = surface.takeChanges()

        look.setCoveredByFullScreenApp(false)
        #expect(surface.takeChanges() == [.cornersHidden(false)])
        await runSwitches()
        await finishSwitch()
        #expect(
            surface.shown == RecordingSurface.Shown(remaps: Self.remaps(Self.dark), backingGrey: Self.dark.backing))
    }
}
