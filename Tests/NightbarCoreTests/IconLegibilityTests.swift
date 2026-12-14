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

    /// macOS paints a slice of the wallpaper behind the menu bar it pulls down over a full-screen
    /// app. Over any colour up to the brightest the remap expects behind white text, or from the
    /// darkest behind black text, the background must turn black and solid parts of icons white.
    /// Faint parts come out fainter (see `MenuBarShading.remapOverWallpaper`), but never brighter
    /// than the icons drawn white on black.
    @Test(arguments: [("white-text", MenuBarShading.darkMenuBar), ("black-text", MenuBarShading.lightMenuBar)])
    func iconsOverWallpaperTurnWhiteOnBlack(name: String, shading: MenuBarShading) throws {
        let sheet = try IconSheet()
        let isTextWhite = shading.foreground > 0.5
        let wallpaper = WallpaperSlice(
            luminances: isTextWhite
                ? 0...MenuBarShading.brightestWallpaperBehindWhiteText
                : MenuBarShading.darkestWallpaperBehindBlackText...1)
        let remap = shading.remapOverWallpaper

        let drawn = sheet.coverage.indices.map { index in
            wallpaper.luminance(at: index % sheet.width, under: sheet.coverage[index], isTextWhite: isTextWhite)
        }
        let shown = drawn.map(remap.apply)

        let background = shown.indices.filter { sheet.coverage[$0] == 0 }
        #expect(background.allSatisfy { shown[$0] == 0 }, "The wallpaper shows through")
        let solid = shown.indices.filter { sheet.coverage[$0] == 1 }
        #expect(!solid.isEmpty)
        #expect(solid.allSatisfy { shown[$0] > 0.99 }, "Solid parts of icons are not white")
        let brightest = try #require(
            shown.indices.max { shown[$0] - sheet.coverage[$0] < shown[$1] - sheet.coverage[$1] })
        #expect(
            shown[brightest] <= sheet.coverage[brightest] + 0.0001,
            "\(sheet.name(at: brightest % sheet.width)) shows \(shown[brightest]) instead of at most \(sheet.coverage[brightest])"
        )
        try record(sheet, drawn: drawn, shown: shown, named: "\(name)-over-wallpaper")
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

    /// The brightness the wallpaper sweeps through, from 0 (black) to 1 (white).
    let luminances: ClosedRange<Float>

    /// How bright a pixel at `column` looks with the menu bar's text covering `coverage` of it.
    func luminance(at column: Int, under coverage: Float, isTextWhite: Bool) -> Float {
        let text = SIMD3<Float>(repeating: isTextWhite ? 1 : 0)
        let wallpaper = colour(at: column)
        return Self.luminance(of: wallpaper + (text - wallpaper) * coverage)
    }

    private func colour(at column: Int) -> SIMD3<Float> {
        let colour = Self.colours[column / Self.bandWidth % Self.colours.count]
        let step = Float(column % Self.sweepWidth) / Float(Self.sweepWidth - 1)
        let target = luminances.lowerBound + step * (luminances.upperBound - luminances.lowerBound)
        let own = Self.luminance(of: colour)
        let end: Float = target > own ? 1 : 0
        return colour + (SIMD3(repeating: end) - colour) * ((target - own) / (end - own))
    }

    private static func luminance(of colour: SIMD3<Float>) -> Float {
        let weights = ColorRemap.luminanceWeights
        return weights[0] * colour.x + weights[1] * colour.y + weights[2] * colour.z
    }
}
