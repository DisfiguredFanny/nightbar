import CoreGraphics
import Testing

@testable import NightbarCore

@MainActor
struct ColorsWindowPlacementTests {
    /// In the middle of the area beside the menu bar and the Dock, on whole points.
    @Test func centersTheWindowInTheVisibleArea() {
        let visible = CGRect(x: 0, y: 82, width: 3440, height: 1328)

        let origin = ColorsWindowController.centeredOrigin(of: CGSize(width: 420, height: 501), in: visible)

        #expect(origin == CGPoint(x: 1510, y: 496))
    }

    @Test func centersOnAScreenLeftOfTheMainOne() {
        let visible = CGRect(x: -1920, y: 0, width: 1920, height: 1050)

        let origin = ColorsWindowController.centeredOrigin(of: CGSize(width: 420, height: 500), in: visible)

        #expect(origin == CGPoint(x: -1170, y: 275))
    }
}
