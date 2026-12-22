import CoreGraphics
import Testing

@testable import NightbarCore

struct DockGeometryTests {
    /// A 3440 by 1440 display, as on the Mac the margins were measured on.
    private let screen = CGRect(x: 0, y: 0, width: 3440, height: 1440)

    private func backdrop(_ rect: CGRect, hidesAutomatically: Bool = false) -> DockBackdropShape? {
        DockGeometry.backdrop(
            for: DockPlacement(rect: rect, hidesAutomatically: hidesAutomatically), screenFrames: [screen],
            mainScreenHeight: screen.height)
    }

    /// CoreDock reported this area for a Dock whose glass covered x 1008 to 2432 and y 1359 to
    /// 1434 in display coordinates, from the top.
    @Test func bottomDockShapeStaysJustInsideTheGlass() throws {
        let shape = try #require(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82)))

        #expect(shape.edge == .bottom)
        #expect(shape.frame == CGRect(x: 1009, y: 6, width: 1422, height: 74))
        // Display y 1359 to 1434 is AppKit y 6 to 81.
        #expect(shape.frame.minY > 5 && shape.frame.maxY < 81)
    }

    @Test func leftDockShapeStaysOffTheLeftEdge() throws {
        let shape = try #require(backdrop(CGRect(x: 0, y: 300, width: 82, height: 840)))

        #expect(shape.edge == .left)
        #expect(shape.frame == CGRect(x: 6, y: 301, width: 74, height: 838))
    }

    @Test func rightDockShapeStaysOffTheRightEdge() throws {
        let shape = try #require(backdrop(CGRect(x: 3358, y: 300, width: 82, height: 840)))

        #expect(shape.edge == .right)
        #expect(shape.frame == CGRect(x: 3360, y: 301, width: 74, height: 838))
    }

    /// The main display's height turns display coordinates into AppKit ones on every screen.
    @Test func placesTheShapeOnTheScreenTheDockIsOn() throws {
        let second = CGRect(x: 3440, y: -200, width: 1920, height: 1080)
        let shape = try #require(
            DockGeometry.backdrop(
                for: DockPlacement(rect: CGRect(x: 4000, y: 1558, width: 800, height: 82), hidesAutomatically: false),
                screenFrames: [screen, second], mainScreenHeight: screen.height))

        #expect(shape.edge == .bottom)
        #expect(shape.frame.minY == -200 + DockGeometry.screenEdgeInset)
    }

    @Test func noShapeForADockThatHidesAutomatically() {
        #expect(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82), hidesAutomatically: true) == nil)
    }

    /// CoreDock reports an empty area while the Dock does not run.
    @Test func noShapeWithoutADock() {
        #expect(backdrop(.zero) == nil)
    }

    @Test func noShapeForADockOnNoScreen() {
        #expect(backdrop(CGRect(x: 5000, y: 1358, width: 1424, height: 82)) == nil)
    }

    /// The glass of a Dock 76 points thick has corners of about 22 points; the shape's are a bit
    /// rounder, so they never show around the glass.
    @Test func cornersGrowWithTheDock() throws {
        let shape = try #require(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82)))

        #expect(shape.cornerRadius > 22 && shape.cornerRadius < 26)
    }

    /// The Dock grew and shrank by 60 points, 30 at each end, for one tile of a Dock whose shape
    /// is 74 points thick.
    @Test func tileShiftsAtTheMeasuredSizeAreExact() {
        #expect(DockGeometry.tileEndShifts(thickness: 74) == 30...30)
    }

    /// Margins that stay the same and margins that scale with the tiles part ways at other sizes.
    @Test func tileShiftsAtOtherSizesSpanBothGuesses() {
        let small = DockGeometry.tileEndShifts(thickness: 34)
        let large = DockGeometry.tileEndShifts(thickness: 140)

        #expect(small.lowerBound == 10 && small.upperBound > 13 && small.upperBound < 14)
        #expect(large.lowerBound > 56 && large.lowerBound < 57 && large.upperBound == 63)
    }

    @Test func movedEndsKeepTheShapeOnItsEdge() throws {
        let shape = try #require(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82)))

        let grown = shape.withEnds(movedOutBy: 30)
        let pulledIn = shape.withEnds(movedOutBy: -30)

        #expect(grown.frame == CGRect(x: 979, y: 6, width: 1482, height: 74))
        #expect(pulledIn.frame == CGRect(x: 1039, y: 6, width: 1362, height: 74))
        #expect(grown.length == 1482 && grown.screenLength == 3440)
    }

    @Test func sideDockMovesItsEndsAlongItsLength() throws {
        let shape = try #require(backdrop(CGRect(x: 0, y: 300, width: 82, height: 840)))

        let pulledIn = shape.withEnds(movedOutBy: -30)

        #expect(pulledIn.frame.minX == shape.frame.minX && pulledIn.frame.width == shape.frame.width)
        #expect(pulledIn.frame.height == shape.frame.height - 60)
        #expect(pulledIn.screenLength == 1440)
    }

    /// The shape grows and shrinks in a band along all of the screen's edge, with room for the
    /// color spilling past it, within the screen.
    @Test func trackSpansTheScreensEdge() throws {
        let bottom = try #require(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82)))
        let left = try #require(backdrop(CGRect(x: 0, y: 300, width: 82, height: 840)))

        #expect(bottom.track == CGRect(x: 0, y: 3, width: 3440, height: 80))
        #expect(left.track == CGRect(x: 3, y: 0, width: 80, height: 1440))
    }

    /// The glass ends a point outside the shape, so the shade over its edge starts past it, on
    /// the spill.
    @Test func rimShadeStartsPastTheGlass() throws {
        let shape = try #require(backdrop(CGRect(x: 1008, y: 1358, width: 1424, height: 82)))

        #expect(shape.rimShadeFrame == CGRect(x: 1007, y: 4, width: 1426, height: 78))
        #expect(shape.rimShadeCornerRadius == shape.cornerRadius + 2)
        #expect(DockGeometry.spillWidth <= 2)
    }

    /// A Dock with one tile is narrower than thick, yet still at the bottom, and too short to pull
    /// in, so its shape stays as it is.
    @Test func shortDockKeepsItsEnds() throws {
        let shape = try #require(backdrop(CGRect(x: 1690, y: 1358, width: 60, height: 82)))

        #expect(shape.edge == .bottom)
        #expect(shape.withEnds(movedOutBy: -30) == shape)
    }

    /// A Dock as wide as the screen touches the sides too.
    @Test func fullWidthDockIsAtTheBottom() throws {
        let shape = try #require(backdrop(CGRect(x: 0, y: 1358, width: 3440, height: 82)))

        #expect(shape.edge == .bottom)
    }
}

struct DockTilesTests {
    @Test func readsTheBundleIDsOfKeptApps() {
        let persistentApps: [Any] = [
            ["tile-data": ["bundle-identifier": "com.apple.Safari", "file-label": "Safari"]],
            ["tile-data": ["bundle-identifier": "com.apple.mail"]],
            ["tile-data": ["file-label": "No bundle ID"]],
            "not a tile",
        ]

        #expect(
            DockTiles.keptBundleIDs(persistentApps: persistentApps)
                == ["com.apple.Safari", "com.apple.mail", "com.apple.finder"])
    }

    @Test func finderIsAlwaysKept() {
        #expect(DockTiles.keptBundleIDs(persistentApps: []) == ["com.apple.finder"])
    }
}
