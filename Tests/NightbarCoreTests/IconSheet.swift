import AppKit
import Testing

@testable import NightbarCore

/// A strip of menu bar icons and text that are hard to keep readable, drawn white on black.
///
/// Each pixel holds how much of it the icons cover, from 0 to 1: their faint parts, such as
/// missing Wi-Fi bars, quiet speaker waves or the empty part of the battery, cover it only in
/// part. `drawnByMacOS(_:)` draws the same coverage the way macOS draws the menu bar over
/// Nightbar's strip, so a test can remap it and compare.
@MainActor
struct IconSheet {
    /// One item on the sheet and the pixel columns it takes up.
    struct Cell {
        let name: String
        let columns: Range<Int>
    }

    /// A standard menu bar, 24 points high, on a Retina screen.
    static let rowCount = 24
    static let scale = 2

    /// Symbols with faint parts. Each is drawn once in one color, as most menu bar icons are,
    /// and once in hierarchical colors, which draws some layers fainter. A variable value below
    /// 1 draws the parts above it faint, like missing Wi-Fi bars.
    private static let symbols: [(name: String, variableValue: Double)] = [
        ("wifi", 0), ("wifi", 0.34), ("wifi", 0.67),
        ("speaker.wave.3.fill", 0), ("speaker.wave.3.fill", 0.34), ("speaker.wave.3.fill", 0.67),
        ("cellularbars", 0.25), ("chart.bar.fill", 0.5), ("dot.radiowaves.left.and.right", 0.5),
        ("battery.0percent", 1), ("battery.25percent", 1), ("battery.100percent.bolt", 1),
        ("cloud.sun.rain.fill", 1), ("person.2.wave.2.fill", 1), ("lock.shield", 1),
        ("moon.stars", 1), ("airplayaudio", 1), ("slider.horizontal.3", 1),
        ("switch.2", 1), ("magnifyingglass", 1), ("mic.fill", 1), ("keyboard", 1),
    ]
    private static let clockWidth: CGFloat = 130
    private static let extraShapesWidth: CGFloat = 40

    let width: Int
    let height: Int
    /// Coverage row by row, top row first.
    let coverage: [Float]
    /// The symbols, one cell each, in the order they are drawn from left to right.
    let symbolCells: [Cell]

    init() throws {
        let images = try Self.symbols.flatMap { symbol in try Self.images(of: symbol) }
        let cellWidth = (images.map(\.size.width).max() ?? 0) + 6
        let symbolsWidth = cellWidth * CGFloat(images.count)
        width = Int(symbolsWidth + Self.clockWidth + Self.extraShapesWidth) * Self.scale
        height = Self.rowCount * Self.scale
        symbolCells = images.indices.map { index in
            let left = Int(CGFloat(index) * cellWidth) * Self.scale
            let name = Self.symbols[index / 2].name + (index.isMultiple(of: 2) ? "" : " (hierarchical)")
            return Cell(name: name, columns: left..<left + Int(cellWidth) * Self.scale)
        }
        coverage = try Self.render(width: width, height: height) { context, pointHeight in
            for (index, image) in images.enumerated() {
                let origin = CGPoint(
                    x: CGFloat(index) * cellWidth + (cellWidth - image.size.width) / 2,
                    y: (pointHeight - image.size.height) / 2)
                image.draw(in: CGRect(origin: origin, size: image.size))
            }
            Self.drawClock(at: CGPoint(x: symbolsWidth + 4, y: 4))
            Self.drawExtraShapes(in: context, at: symbolsWidth + Self.clockWidth, height: pointHeight)
        }
    }

    /// The strongest coverage in `cell`.
    func maxCoverage(in cell: Cell) -> Float {
        (0..<height).flatMap { row in cell.columns.map { coverage[row * width + $0] } }.max() ?? 0
    }

    /// What macOS shows over Nightbar's strip: `shading`'s background where nothing covers a
    /// pixel, its foreground where an icon covers it fully, and a straight blend in between.
    func drawnByMacOS(_ shading: MenuBarShading) -> [Float] {
        coverage.indices.map { index in
            let row = index / width
            let background = shading.background(at: (Float(row) + 0.5) / Float(height))
            let part = coverage[index]
            return background * (1 - part) + shading.foreground * part
        }
    }

    /// What Nightbar's contrast layer shows over `pixels`: read as they are, each row remapped for
    /// `shading` and drawn in `palette`.
    func remapped(
        _ pixels: [Float], with shading: MenuBarShading, in palette: ColorRemap.Palette = .blackAndWhite
    ) -> [SIMD3<Float>] {
        let rows = shading.remaps(rowCount: Self.rowCount).map {
            ColorRemapRow(reading: .asIs, remap: $0, palette: palette)
        }
        return pixels.indices.map { index in
            let pixel = SIMD3(repeating: pixels[index])
            // Read as it is, a point's surroundings play no part.
            return rows[index / width / Self.scale].shown(pixel, surroundings: pixel)
        }
    }

    /// The icons drawn in `palette`: its background where nothing covers a pixel, its text color
    /// where an icon covers it fully, and a straight blend in between.
    func drawn(in palette: ColorRemap.Palette) -> [SIMD3<Float>] {
        coverage.map { palette.background + (palette.text - palette.background) * $0 }
    }

    /// What lies at pixel column `column`, for test messages.
    func name(at column: Int) -> String {
        symbolCells.first { $0.columns.contains(column) }?.name ?? "the clock or the extra shapes"
    }

    // MARK: - Drawing

    private static func images(of symbol: (name: String, variableValue: Double)) throws -> [NSImage] {
        let image = try #require(
            NSImage(systemSymbolName: symbol.name, variableValue: symbol.variableValue, accessibilityDescription: nil),
            "No SF Symbol named \(symbol.name)")
        let size = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let oneColor = try #require(image.withSymbolConfiguration(size.applying(.init(paletteColors: [.white]))))
        let hierarchical = try #require(
            image.withSymbolConfiguration(size.applying(.init(hierarchicalColor: .white))))
        return [oneColor, hierarchical]
    }

    private static func drawClock(at origin: CGPoint) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.menuBarFont(ofSize: 0),
            .foregroundColor: NSColor.white,
        ]
        NSAttributedString(string: "Tue 1. Dec 13:02", attributes: attributes).draw(at: origin)
    }

    /// A hairline one pixel wide and blocks at 10 % and 20 % strength.
    private static func drawExtraShapes(in context: CGContext, at x: CGFloat, height: CGFloat) {
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: x + 4, y: 4, width: 0.5, height: height - 8))
        context.setFillColor(gray: 1, alpha: 0.1)
        context.fill(CGRect(x: x + 10, y: 6, width: 10, height: height - 12))
        context.setFillColor(gray: 1, alpha: 0.2)
        context.fill(CGRect(x: x + 24, y: 6, width: 10, height: height - 12))
    }

    /// Runs `draw` in a black bitmap measured in points and returns how bright each pixel is, from
    /// 0 to 1, top row first. The bitmap is RGB, because SF Symbols draw nothing into a grey one.
    private static func render(
        width: Int, height: Int, draw: (_ context: CGContext, _ pointHeight: CGFloat) -> Void
    ) throws -> [Float] {
        let bytesPerPixel = 4
        let context = try #require(
            CGContext(
                data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * bytesPerPixel,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: CGFloat(scale), y: CGFloat(scale))

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        draw(context, CGFloat(rowCount))
        NSGraphicsContext.restoreGraphicsState()

        let bytes = try #require(context.data).bindMemory(to: UInt8.self, capacity: width * height * bytesPerPixel)
        return (0..<width * height).map { Float(bytes[$0 * bytesPerPixel]) / 255 }
    }
}
