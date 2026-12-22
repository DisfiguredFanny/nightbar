import CoreGraphics
import Testing

@testable import NightbarCore

struct DockRimShadeTests {
    private func shade(_ edge: DockEdge) -> DockRimShade {
        DockRimShade(edge: edge, cornerRadius: 26, color: .black, scale: 2)
    }

    /// Solid over the glass's rim, then fading inward to nothing where the shade ends.
    @Test func coversTheRimThenFades() {
        let opaqueShare = DockRimShade.opaqueWidth / shade(.bottom).width

        #expect(DockRimShade.alpha(atShare: 0) == 1)
        #expect(DockRimShade.alpha(atShare: opaqueShare) == 1)
        #expect(DockRimShade.alpha(atShare: opaqueShare + 0.001) <= DockGeometry.rimShadeStrength)
        #expect(DockRimShade.alpha(atShare: 0.9) < DockRimShade.alpha(atShare: 0.5))
        #expect(DockRimShade.alpha(atShare: 1) == 0)
    }

    /// Along the screen's edge the shade stays clear of the dots under running apps.
    @Test func staysNarrowAlongTheScreensEdge() {
        let bottom = shade(.bottom)
        let left = shade(.left)
        let wide = bottom.width + 26
        let narrow = bottom.screenEdgeWidth + 26

        #expect(bottom.size == CGSize(width: 2 * wide + 1, height: wide + narrow + 1))
        #expect(bottom.contentsCenter.minY == narrow / bottom.size.height)
        #expect(left.size == CGSize(width: wide + narrow + 1, height: 2 * wide + 1))
        #expect(left.contentsCenter.minX == narrow / left.size.width)
    }

    @Test func drawsAtTheScreensPixels() throws {
        let shade = shade(.bottom)
        let image = try #require(shade.makeImage())

        #expect(image.width == Int((shade.size.width * 2).rounded(.up)))
        #expect(image.height == Int((shade.size.height * 2).rounded(.up)))
    }
}
