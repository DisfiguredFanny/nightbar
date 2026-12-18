import AppKit
import Testing

@testable import NightbarCore

/// Draws hard menu bar icons the way macOS draws them over Nightbar's backing, remaps them like the
/// contrast layer does (see `ColorRemapRow`), and checks they look as if macOS had drawn them
/// white on black: solid parts white, faint parts just as faint, background black. In colors the
/// user chose, black stands for the background color and white for the text color.
///
/// Run `swift test --attachments-path <folder>` to save each case as a picture: what macOS
/// draws, what Nightbar shows, and the icons drawn white on black, or in the chosen colors.
@MainActor
struct IconLegibilityTests {
    /// How far a remapped pixel may be from the icons drawn white on black, in any color channel.
    /// Values near the background turn black (see `ColorRemap.backgroundTolerance`), which costs a
    /// little.
    private static let maxDifference: Float = 0.06
    /// How far a pixel the remap turns exactly black or white may be from it, for rounding.
    private static let roundingError: Float = 0.0001

    /// Black and white, and colors the user may choose in the Colors… window. In amber on navy no
    /// channel of the background is 0 or 1, so the remap draws the background exactly; in pink on
    /// green the red and green channels are, so there the background tolerance holds (see
    /// `ColorRemap.matrix(drawingIn:)`).
    nonisolated private static let palettes = [
        NamedPalette(name: "black-and-white", palette: .blackAndWhite),
        NamedPalette(name: "amber-on-navy", palette: .init(background: [0.08, 0.12, 0.3], text: [1, 0.8, 0.45])),
        NamedPalette(name: "pink-on-green", palette: .init(background: [0, 1, 0.4], text: [1, 0.2, 0.9])),
    ]

    /// Guards the other tests: an icon that draws nothing would pass them. Wi-Fi without bars
    /// draws only faint parts, at about 0.3.
    @Test func everyIconDraws() throws {
        let sheet = try IconSheet()

        for cell in sheet.symbolCells {
            #expect(sheet.maxCoverage(in: cell) > 0.25, "\(cell.name) draws nothing")
        }
    }

    @Test(
        arguments: [
            NamedShading(name: "dark", shading: .darkMenuBar),
            NamedShading(name: "light", shading: .lightMenuBar),
            NamedShading(name: "reduced-transparency-dark", shading: .reducedTransparencyDarkMenuBar),
            NamedShading(name: "reduced-transparency-light", shading: .reducedTransparencyLightMenuBar),
        ], palettes)
    func iconsLookAsIfDrawnWhiteOnBlack(shading: NamedShading, palette: NamedPalette) throws {
        let sheet = try IconSheet()
        let drawn = sheet.drawnByMacOS(shading.shading)

        let shown = sheet.remapped(drawn, with: shading.shading, in: palette.palette)

        let expected = sheet.drawn(in: palette.palette)
        try expectLooksLike(expected, sheet, shown: shown)
        try record(
            [drawn.map { SIMD3(repeating: $0) }, shown, expected], of: sheet,
            named: "\(shading.name)-menu-bar-\(palette.name)")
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
        #expect(background.allSatisfy { shown[$0] == .zero })
        try record(
            [drawn.map { SIMD3(repeating: $0) }, shown, sheet.drawn(in: .blackAndWhite)], of: sheet,
            named: "\(name)-off-grey")
    }

    /// macOS paints a slice of the wallpaper behind the menu bar it pulls down over a full-screen
    /// app, and draws text and icons as a share of it. Read relative to the wallpaper (see
    /// `ColorRemapView.Reading`), the icons must look as if drawn white on black over every color
    /// and brightness macOS draws that text over, but for what the remap turns black near the
    /// wallpaper (see `MenuBarShading.wallpaperTolerance`). The test reads relative to the wallpaper
    /// itself; the blurred surroundings Core Animation reads take in a little of the icons too.
    @Test(arguments: [true, false], palettes)
    func iconsOverWallpaperLookAsIfDrawnWhiteOnBlack(isTextWhite: Bool, palette: NamedPalette) throws {
        let sheet = try IconSheet()
        let wallpaper = WallpaperSlice(luminances: isTextWhite ? 0...0.7 : 0.3...1)
        let text = SIMD3<Float>(repeating: isTextWhite ? 1 : 0)
        let row = ColorRemapRow(
            reading: .relativeToSurroundings(isTextWhite: isTextWhite), remap: MenuBarShading.remapOverWallpaper,
            palette: palette.palette)

        var drawn: [SIMD3<Float>] = []
        var shown: [SIMD3<Float>] = []
        for index in sheet.coverage.indices {
            let surroundings = wallpaper.color(at: index % sheet.width)
            let pixel = surroundings + (text - surroundings) * sheet.coverage[index]
            drawn.append(pixel)
            shown.append(row.shown(pixel, surroundings: surroundings))
        }

        let expected = sheet.drawn(in: palette.palette)
        try expectLooksLike(
            expected, sheet, shown: shown, maxDifference: MenuBarShading.wallpaperTolerance + Self.maxDifference)
        try record(
            [drawn, shown, expected], of: sheet,
            named: "\(isTextWhite ? "white" : "black")-text-over-wallpaper-\(palette.name)")
    }

    /// Checks `shown` looks like `expected`, the icons drawn in a palette, within `maxDifference`,
    /// and shows exactly the background color where no icon is and the text color where an icon
    /// covers a pixel fully.
    private func expectLooksLike(
        _ expected: [SIMD3<Float>], _ sheet: IconSheet, shown: [SIMD3<Float>], maxDifference: Float = maxDifference
    ) throws {
        // Channel by channel rather than with vector maths, which a debug build runs many times slower.
        let differences = zip(shown, expected).map { shown, expected in
            max(abs(shown.x - expected.x), abs(shown.y - expected.y), abs(shown.z - expected.z))
        }
        let worst = try #require(differences.indices.max { differences[$0] < differences[$1] })
        #expect(
            differences[worst] <= maxDifference,
            "\(sheet.name(at: worst % sheet.width)) shows \(shown[worst]) instead of \(expected[worst]) at x \(worst % sheet.width), y \(worst / sheet.width)"
        )

        let fullStrokes = sheet.coverage.indices.filter { sheet.coverage[$0] == 1 }
        try #require(!fullStrokes.isEmpty)
        #expect(fullStrokes.allSatisfy { differences[$0] <= Self.roundingError }, "Full strokes miss the text color")
        let background = sheet.coverage.indices.filter { sheet.coverage[$0] == 0 }
        #expect(background.allSatisfy { differences[$0] <= Self.roundingError }, "The background misses its color")
    }

    /// Saves `pictures` of the sheet one above the other: what macOS draws, what Nightbar shows
    /// and the icons drawn white on black or in the chosen colors.
    private func record(_ pictures: [[SIMD3<Float>]], of sheet: IconSheet, named name: String) throws {
        var pixels: [UInt8] = []
        pixels.reserveCapacity(pictures.count * sheet.coverage.count * 3)
        for picture in pictures {
            for color in picture {
                pixels.append(Self.byte(color.x))
                pixels.append(Self.byte(color.y))
                pixels.append(Self.byte(color.z))
            }
        }
        let image = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: sheet.width, pixelsHigh: sheet.height * pictures.count,
                bitsPerSample: 8, samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: sheet.width * 3, bitsPerPixel: 24))
        try #require(image.bitmapData).update(from: pixels, count: pixels.count)
        Attachment.record(try #require(image.cgImage), named: "\(name).png", as: .png)
    }

    /// A color channel from 0 to 1 as a byte from 0 to 255.
    private static func byte(_ channel: Float) -> UInt8 {
        UInt8((channel * 255).rounded())
    }
}

/// A menu bar shading and the name its pictures are saved under.
struct NamedShading: CustomTestStringConvertible {
    let name: String
    let shading: MenuBarShading

    var testDescription: String { name }
}

/// A palette and the name its pictures are saved under.
struct NamedPalette: CustomTestStringConvertible {
    let name: String
    let palette: ColorRemap.Palette

    var testDescription: String { name }
}

/// A slice of wallpaper behind the menu bar: bands of color, each swept across a range of
/// brightness, so every color shows at every brightness in the range somewhere.
private struct WallpaperSlice {
    /// Blue, purple, teal, green, orange and red, as on macOS wallpapers. Each is mixed with
    /// black or white to reach the brightness wanted.
    private static let colors: [SIMD3<Float>] = [
        [0.25, 0.2, 0.85], [0.55, 0.25, 0.75], [0.1, 0.6, 0.65], [0.45, 0.7, 0.35], [0.95, 0.55, 0.15],
        [0.85, 0.15, 0.2],
    ]
    /// Pixel columns per color band and per sweep through the brightness range. They share no
    /// factor, so the bands and sweeps keep shifting against each other.
    private static let bandWidth = 53
    private static let sweepWidth = 211

    private static let luminanceWeights = SIMD3<Float>(ColorRemap.luminanceWeights)

    /// The brightness the wallpaper sweeps through, from 0 (black) to 1 (white).
    let luminances: ClosedRange<Float>

    static func luminance(of color: SIMD3<Float>) -> Float {
        (luminanceWeights * color).sum()
    }

    func color(at column: Int) -> SIMD3<Float> {
        let color = Self.colors[column / Self.bandWidth % Self.colors.count]
        let step = Float(column % Self.sweepWidth) / Float(Self.sweepWidth - 1)
        let target = luminances.lowerBound + step * (luminances.upperBound - luminances.lowerBound)
        let own = Self.luminance(of: color)
        let end: Float = target > own ? 1 : 0
        return color + (SIMD3(repeating: end) - color) * ((target - own) / (end - own))
    }
}
