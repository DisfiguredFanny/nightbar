import CoreGraphics
import Testing

@testable import NightbarCore

struct DockTilePredictionTests {
    private let screen = CGRect(x: 0, y: 0, width: 3440, height: 1440)

    /// The shape for a bottom Dock 82 points thick, `width` long, in the middle of the screen.
    private func reported(width: CGFloat, thickness: CGFloat = 74) -> DockBackdropShape {
        DockBackdropShape(
            frame: CGRect(x: (screen.width - width) / 2, y: 6, width: width, height: thickness), edge: .bottom,
            screenFrame: screen)
    }

    @Test func withNothingPendingTheShapeIsAsReported() {
        let prediction = DockTilePrediction()

        #expect(prediction.shape(from: reported(width: 1422)) == reported(width: 1422))
    }

    /// On the Dock these were measured on, a tile moved each end 30 points.
    @Test func launchMovesTheEndsOutByATile() {
        var prediction = DockTilePrediction()

        prediction.tileWillAppear()

        #expect(prediction.shape(from: reported(width: 1422)) == reported(width: 1482))
    }

    @Test func quitPullsTheEndsInByATile() {
        var prediction = DockTilePrediction()

        prediction.tileWillLeave()

        #expect(prediction.shape(from: reported(width: 1482)) == reported(width: 1422))
    }

    /// The Dock reports the size predicted, so the shape stays where it moved to.
    @Test func reportOfThePredictedSizeEndsThePrediction() {
        var prediction = DockTilePrediction()
        prediction.tileWillAppear()

        prediction.dockDidReport(from: reported(width: 1422), to: reported(width: 1482))

        #expect(!prediction.isPending)
        #expect(prediction.shape(from: reported(width: 1482)) == reported(width: 1482))
    }

    @Test func twoAppsThatQuitPullInTwoTilesUntilBothAreReported() {
        var prediction = DockTilePrediction()
        prediction.tileWillLeave()
        prediction.tileWillLeave()

        #expect(prediction.shape(from: reported(width: 1482)) == reported(width: 1362))

        prediction.dockDidReport(from: reported(width: 1482), to: reported(width: 1422))

        #expect(prediction.pendingTiles == -1)
        #expect(prediction.shape(from: reported(width: 1422)) == reported(width: 1362))
    }

    /// An app that quits before the Dock has grown for it leaves the Dock as it is.
    @Test func launchAndQuitCancelOut() {
        var prediction = DockTilePrediction()
        prediction.tileWillAppear()
        prediction.tileWillLeave()

        #expect(!prediction.isPending)
    }

    /// Where the guesses differ, the ends move out by the least a tile could take, so they stay
    /// inside the glass, and pull in by the most.
    @Test func atAnotherSizeTheShapeStaysInsideTheGlass() {
        var prediction = DockTilePrediction()
        let shifts = DockGeometry.tileEndShifts(thickness: 34)

        prediction.tileWillAppear()
        #expect(prediction.shape(from: reported(width: 600, thickness: 34)).length == 600 + 2 * shifts.lowerBound)

        prediction.forget()
        prediction.tileWillLeave()
        #expect(prediction.shape(from: reported(width: 600, thickness: 34)).length == 600 - 2 * shifts.upperBound)
    }

    /// Once the Dock has shown how far a tile moves its ends, the next tile moves them that far.
    @Test func learnsHowFarATileMovesTheEnds() {
        var prediction = DockTilePrediction()
        prediction.tileWillAppear()
        prediction.dockDidReport(from: reported(width: 600, thickness: 34), to: reported(width: 624, thickness: 34))

        prediction.tileWillLeave()

        #expect(prediction.shape(from: reported(width: 624, thickness: 34)) == reported(width: 600, thickness: 34))
    }

    /// A Dock that fills its screen's edge shrinks its tiles instead of growing.
    @Test func doesNotGrowAlongAllOfTheScreensEdge() {
        var prediction = DockTilePrediction()

        prediction.tileWillAppear()

        #expect(prediction.shape(from: reported(width: 3300)) == reported(width: 3300))
    }

    /// The Dock shrank where it was to grow, or changed thickness: what is pending no longer holds.
    @Test func unexpectedReportsEndThePrediction() {
        var shrank = DockTilePrediction()
        shrank.tileWillAppear()
        shrank.dockDidReport(from: reported(width: 1482), to: reported(width: 1422))

        var resized = DockTilePrediction()
        resized.tileWillLeave()
        resized.dockDidReport(from: reported(width: 1482), to: reported(width: 1300, thickness: 60))

        #expect(!shrank.isPending)
        #expect(!resized.isPending)
    }

    /// A report that keeps the Dock's length, such as one for its hiding, leaves the tiles pending.
    @Test func reportOfTheSameLengthKeepsThePrediction() {
        var prediction = DockTilePrediction()
        prediction.tileWillLeave()

        prediction.dockDidReport(from: reported(width: 1482), to: reported(width: 1482))

        #expect(prediction.pendingTiles == -1)
    }
}
