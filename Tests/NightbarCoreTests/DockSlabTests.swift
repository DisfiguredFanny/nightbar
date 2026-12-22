import CoreGraphics
import Testing

@testable import NightbarCore

struct DockSlabTests {
    private let slab = DockSlab(cornerRadius: 24, spill: 16, color: .black, scale: 2)

    /// The corners and the spill on each side, and one point between them to stretch.
    @Test func stretchesAlongItsMiddle() {
        #expect(slab.margin == 40)
        #expect(slab.size == 81)
        #expect(slab.contentsCenter == CGRect(x: 40.0 / 81, y: 40.0 / 81, width: 1.0 / 81, height: 1.0 / 81))
    }

    /// The color stays solid next to the glass, where it masks the edge, then fades out.
    @Test func spillIsSolidThenFades() {
        let solid = 16 * DockGeometry.solidSpillFraction

        #expect(slab.alpha(atDistance: 0) == 1)
        #expect(slab.alpha(atDistance: solid) == 1)
        #expect(slab.alpha(atDistance: (solid + 16) / 2) == 0.5)
        #expect(slab.alpha(atDistance: 16) == 0)
        #expect(slab.alpha(atDistance: 20) == 0)
    }

    /// Glass edges, as macOS draws them, need no spill.
    @Test func withoutSpillOnlyTheSlabIsColored() {
        let plain = DockSlab(cornerRadius: 24, spill: 0, color: .black, scale: 2)

        #expect(plain.alpha(atDistance: 0) == 1)
        #expect(plain.alpha(atDistance: 1) == 0)
        #expect(plain.size == 49)
    }

    @Test func drawsAtTheScreensPixels() throws {
        let image = try #require(slab.makeImage())

        #expect(image.width == 162 && image.height == 162)
    }
}
