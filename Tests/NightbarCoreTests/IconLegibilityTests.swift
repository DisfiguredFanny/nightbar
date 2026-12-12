import AppKit
import Testing

@testable import NightbarCore

/// Draws hard menu bar icons the way macOS draws them over Nightbar's strip, remaps them like the
/// contrast layer does, and checks they look as if macOS had drawn them white on black: solid
/// parts white, faint parts just as faint, background black.
///
/// Run `swift test --attachments-path <folder>` to save each case as a picture: what macOS
/// draws, what Nightbar shows, and the icons drawn white on black.
@MainActor
struct IconLegibilityTests {
    /// How far a remapped pixel may be from the icons drawn white on black. Values near the
    /// background turn black (see `ColorRemap.backgroundTolerance`), which costs a little.
    private static let maxDifference: Float = 0.06

    /// Guards the other tests: an icon that draws nothing would pass them. Wi-Fi without bars
    /// draws only faint parts, at about 0.3.
    @Test func everyIconDraws() throws {
        let sheet = try IconSheet()

        for cell in sheet.symbolCells {
            #expect(sheet.maxCoverage(in: cell) > 0.25, "\(cell.name) draws nothing")
        }
    }

    @Test(arguments: [
        ("dark", MenuBarShading.darkMenuBar),
        ("light", MenuBarShading.lightMenuBar),
        ("reduced-transparency-dark", MenuBarShading.reducedTransparencyDarkMenuBar),
        ("reduced-transparency-light", MenuBarShading.reducedTransparencyLightMenuBar),
    ])
    func iconsLookAsIfDrawnWhiteOnBlack(name: String, shading: MenuBarShading) throws {
        let sheet = try IconSheet()

        let shown = sheet.remapped(sheet.drawnByMacOS(shading), with: shading)

        let worst = try #require(
            shown.indices.max { lhs, rhs in
                difference(shown, sheet.coverage, at: lhs) < difference(shown, sheet.coverage, at: rhs)
            })
        #expect(
            difference(shown, sheet.coverage, at: worst) <= Self.maxDifference,
            "\(sheet.name(at: worst % sheet.width)) shows \(shown[worst]) instead of \(sheet.coverage[worst]) at x \(worst % sheet.width), y \(worst / sheet.width)"
        )
        try record(sheet, drawn: sheet.drawnByMacOS(shading), shown: shown, named: "\(name)-menu-bar")
    }

    /// macOS's grey may come out a little lighter or darker than Nightbar expects, for example
    /// on another screen. The background must still turn black, not dark grey.
    @Test(arguments: [
        (
            "dark", MenuBarShading.darkMenuBar,
            MenuBarShading(topBackground: 0.03, bottomBackground: 0.03, foreground: 0.9)
        ),
        (
            "reduced-transparency-darker", MenuBarShading.reducedTransparencyDarkMenuBar,
            MenuBarShading(topBackground: 0.11, bottomBackground: 0.11, foreground: 1)
        ),
        (
            "reduced-transparency-lighter", MenuBarShading.reducedTransparencyDarkMenuBar,
            MenuBarShading(topBackground: 0.14, bottomBackground: 0.14, foreground: 1)
        ),
        (
            "reduced-transparency-light-darker", MenuBarShading.reducedTransparencyLightMenuBar,
            MenuBarShading(topBackground: 0.84, bottomBackground: 0.84, foreground: 0)
        ),
        (
            "reduced-transparency-light-lighter", MenuBarShading.reducedTransparencyLightMenuBar,
            MenuBarShading(topBackground: 0.87, bottomBackground: 0.87, foreground: 0)
        ),
        (
            "light-darker", MenuBarShading.lightMenuBar,
            MenuBarShading(topBackground: 0.435, bottomBackground: 0.28, foreground: 0)
        ),
        (
            "light-lighter", MenuBarShading.lightMenuBar,
            MenuBarShading(topBackground: 0.465, bottomBackground: 0.3, foreground: 0)
        ),
    ])
    func backgroundStaysBlackWhenGreyIsSlightlyOff(name: String, expected: MenuBarShading, actual: MenuBarShading)
        throws
    {
        let sheet = try IconSheet()

        let drawn = sheet.drawnByMacOS(actual)
        let shown = sheet.remapped(drawn, with: expected)

        let background = shown.indices.filter { sheet.coverage[$0] == 0 }
        #expect(background.allSatisfy { shown[$0] == 0 })
        try record(sheet, drawn: drawn, shown: shown, named: "\(name)-off-grey")
    }

    private func difference(_ shown: [Float], _ coverage: [Float], at index: Int) -> Float {
        abs(shown[index] - coverage[index])
    }

    /// Saves what macOS draws, what Nightbar shows and the white-on-black icons, one above the other.
    private func record(_ sheet: IconSheet, drawn: [Float], shown: [Float], named name: String) throws {
        let pixels = (drawn + shown + sheet.coverage).map { UInt8(($0 * 255).rounded()) }
        let image = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: sheet.width, pixelsHigh: sheet.height * 3,
                bitsPerSample: 8, samplesPerPixel: 1, hasAlpha: false, isPlanar: false,
                colorSpaceName: .deviceWhite, bytesPerRow: sheet.width, bitsPerPixel: 8))
        try #require(image.bitmapData).update(from: pixels, count: pixels.count)
        let png = try #require(image.representation(using: .png, properties: [:]))
        Attachment.record(png, named: "\(name).png")
    }
}
