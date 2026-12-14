import AppKit
import Testing

@testable import NightbarCore

/// Draws hard menu bar icons the way macOS draws them over Nightbar's backing, remaps them like the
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

        try expectLooksAsIfDrawnWhiteOnBlack(sheet, shown: shown)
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
            MenuBarShading(topBackground: 0.97, bottomBackground: 0.97, foreground: 0)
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

    /// macOS paints a slice of the wallpaper behind the menu bar it pulls down over a full-screen
    /// app, and draws text and icons as a share of it. Read relative to the wallpaper (see
    /// `ColorRemapView.Reading`), the icons must look as if drawn white on black over every colour
    /// and brightness macOS draws that text over, but for what the remap turns black near the
    /// wallpaper (see `MenuBarShading.wallpaperTolerance`). The test reads relative to the wallpaper
    /// itself; the blurred surroundings Core Animation reads take in a little of the icons too.
    @Test(arguments: [("white-text", true), ("black-text", false)])
    func iconsOverWallpaperLookAsIfDrawnWhiteOnBlack(name: String, isTextWhite: Bool) throws {
        let sheet = try IconSheet()
        let wallpaper = WallpaperSlice(luminances: isTextWhite ? 0...0.7 : 0.3...1)
        let text = SIMD3<Float>(repeating: isTextWhite ? 1 : 0)
        let remap = MenuBarShading.remapOverWallpaper

        var drawn: [Float] = []
        var shown: [Float] = []
        for index in sheet.coverage.indices {
            let surroundings = wallpaper.colour(at: index % sheet.width)
            let pixel = surroundings + (text - surroundings) * sheet.coverage[index]
            let brightness = WallpaperSlice.luminance(of: pixel)
            let surroundingBrightness = WallpaperSlice.luminance(of: surroundings)
            let relative =
                isTextWhite ? (1 - brightness) / (1 - surroundingBrightness) : brightness / surroundingBrightness
            drawn.append(brightness)
            shown.append(remap.apply(relative))
        }

        try expectLooksAsIfDrawnWhiteOnBlack(
            sheet, shown: shown, maxDifference: MenuBarShading.wallpaperTolerance + Self.maxDifference)
        try record(sheet, drawn: drawn, shown: shown, named: "\(name)-over-wallpaper")
    }

    private func expectLooksAsIfDrawnWhiteOnBlack(
        _ sheet: IconSheet, shown: [Float], maxDifference: Float = maxDifference
    ) throws {
        let worst = try #require(
            shown.indices.max { lhs, rhs in
                difference(shown, sheet.coverage, at: lhs) < difference(shown, sheet.coverage, at: rhs)
            })
        #expect(
            difference(shown, sheet.coverage, at: worst) <= maxDifference,
            "\(sheet.name(at: worst % sheet.width)) shows \(shown[worst]) instead of \(sheet.coverage[worst]) at x \(worst % sheet.width), y \(worst / sheet.width)"
        )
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

/// A slice of wallpaper behind the menu bar: bands of colour, each swept across a range of
/// brightness, so every colour shows at every brightness in the range somewhere.
private struct WallpaperSlice {
    /// Blue, purple, teal, green, orange and red, as on macOS wallpapers. Each is mixed with
    /// black or white to reach the brightness wanted.
    private static let colours: [SIMD3<Float>] = [
        [0.25, 0.2, 0.85], [0.55, 0.25, 0.75], [0.1, 0.6, 0.65], [0.45, 0.7, 0.35], [0.95, 0.55, 0.15],
        [0.85, 0.15, 0.2],
    ]
    /// Pixel columns per colour band and per sweep through the brightness range. They share no
    /// factor, so the bands and sweeps keep shifting against each other.
    private static let bandWidth = 53
    private static let sweepWidth = 211

    private static let luminanceWeights = SIMD3<Float>(ColorRemap.luminanceWeights)

    /// The brightness the wallpaper sweeps through, from 0 (black) to 1 (white).
    let luminances: ClosedRange<Float>

    static func luminance(of colour: SIMD3<Float>) -> Float {
        (luminanceWeights * colour).sum()
    }

    func colour(at column: Int) -> SIMD3<Float> {
        let colour = Self.colours[column / Self.bandWidth % Self.colours.count]
        let step = Float(column % Self.sweepWidth) / Float(Self.sweepWidth - 1)
        let target = luminances.lowerBound + step * (luminances.upperBound - luminances.lowerBound)
        let own = Self.luminance(of: colour)
        let end: Float = target > own ? 1 : 0
        return colour + (SIMD3(repeating: end) - colour) * ((target - own) / (end - own))
    }
}
