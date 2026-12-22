import CoreGraphics
import Testing

@testable import NightbarCore

/// How long the state reads the window list every frame after an event, when the window server
/// reports each move of the menu bar.
struct MenuBarRevealStateBurstTests {
    @Test(arguments: [MenuBarRevealState.Event.presentationOptionsChanged, .activeSpaceChanged])
    func burstEndsAfterOneSecond(event: MenuBarRevealState.Event) {
        var state = MenuBarRevealState()
        state.handle(event, at: 0)

        state.handle(.pollTick, at: 0.99)
        #expect(state.keepsReadingEveryFrame)
        state.handle(.pollTick, at: 1.01)
        #expect(!state.keepsReadingEveryFrame)
    }

    @Test func readingSettlesForATenthOfASecondAfterAMenuBarMove() {
        var state = MenuBarRevealState()
        state.handle(.menuBarWindowMoved, at: 0)

        state.handle(.pollTick, at: 0.09)
        #expect(state.keepsReadingEveryFrame)
        state.handle(.pollTick, at: 0.11)
        #expect(!state.keepsReadingEveryFrame)
    }

    @Test func menuBarMoveNearTheEndOfABurstExtendsIt() {
        var state = MenuBarRevealState()
        state.handle(.presentationOptionsChanged, at: 0)
        state.handle(.menuBarWindowMoved, at: 0.95)

        state.handle(.pollTick, at: 1.04)
        #expect(state.keepsReadingEveryFrame)
        state.handle(.pollTick, at: 1.06)
        #expect(!state.keepsReadingEveryFrame)
    }

    @Test func menuBarMoveNeverShortensABurst() {
        var state = MenuBarRevealState()
        state.handle(.presentationOptionsChanged, at: 0)
        state.handle(.menuBarWindowMoved, at: 0.1)

        state.handle(.pollTick, at: 0.99)
        #expect(state.keepsReadingEveryFrame)
    }

    /// The window server reports the menu bar sliding back up, so a pulled-down menu bar needs
    /// no reading once the burst ends.
    @Test func stopsOnceTheBurstEndsWhileTheMenuBarIsDown() {
        let pulledDown = [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp]
        var state = MenuBarRevealState()
        state.handle(.menuBarWindowMoved, at: 0, windows: pulledDown, pointer: RevealScene.menuBar)

        state.handle(.pollTick, at: 0.2, windows: pulledDown, pointer: RevealScene.menuBar)
        #expect(state.revealedDisplayIDs == [1])
        #expect(!state.keepsReadingEveryFrame)
    }

    /// Someone who asks for a reading only wants the sets to be right now.
    @Test func readingOnRequestLeavesReadingEveryFrameAsItWas() {
        var state = MenuBarRevealState()
        state.handle(.presentationOptionsChanged, at: 0)

        state.handle(.readingRequested, at: 2)
        #expect(state.keepsReadingEveryFrame)
        state.handle(.pollTick, at: 2)
        #expect(!state.keepsReadingEveryFrame)
    }
}

/// When the state reads the window list every frame without reports on the menu bar window.
struct MenuBarRevealStateFollowingTests {
    @Test func followsThePointerOnTheMenuBarOfAFullScreenAppUntilItLeaves() {
        var state = MenuBarRevealState()
        state.handle(
            .pointerMoved, windows: [RevealScene.fullScreenApp], pointer: RevealScene.menuBar,
            reportsMenuBarWindowMoves: false)
        #expect(state.keepsReadingEveryFrame)

        state.handle(
            .pointerMoved, at: 0.5, windows: [RevealScene.fullScreenApp], pointer: RevealScene.elsewhere,
            reportsMenuBarWindowMoves: false)
        #expect(!state.keepsReadingEveryFrame)
    }

    @Test func doesNotFollowThePointerOnTheMenuBarOfADesktop() {
        var state = MenuBarRevealState()
        state.handle(
            .pointerMoved, windows: [RevealScene.menuBar(atY: 0), RevealScene.maximisedApp],
            pointer: RevealScene.menuBar,
            reportsMenuBarWindowMoves: false)

        #expect(!state.keepsReadingEveryFrame)
    }

    /// A menu opened from a pulled-down menu bar keeps it down while the pointer is in the menu.
    @Test func followsAPulledDownMenuBarUntilItSlidesUp() {
        var state = MenuBarRevealState()
        state.handle(
            .pollTick, windows: [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp],
            reportsMenuBarWindowMoves: false)
        #expect(state.keepsReadingEveryFrame)

        state.handle(
            .pollTick, at: 0.5, windows: [RevealScene.menuBar(atY: -33), RevealScene.fullScreenApp],
            reportsMenuBarWindowMoves: false)
        #expect(!state.keepsReadingEveryFrame)
    }
}

/// What the state reports after each event.
struct MenuBarRevealStateChangeTests {
    @Test func reportsAChangeOnlyWhenTheSetsChange() {
        let readings = [
            [RevealScene.fullScreenApp],
            [RevealScene.fullScreenApp],
            [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp],
            [RevealScene.menuBar(atY: -10), RevealScene.fullScreenApp],
            [],
        ]
        var state = MenuBarRevealState()

        let changes = readings.map { state.handle(.pollTick, windows: $0) }

        #expect(changes == [true, false, true, false, true])
    }

    /// The window list shows the slide late, so the menu bar turns black before macOS starts it.
    @Test func pointerReachingTheTopEdgeOfAFullScreenAppPullsTheMenuBarDownAtOnce() {
        var state = MenuBarRevealState()
        state.handle(.pollTick, windows: [RevealScene.fullScreenApp])

        let changed = state.handle(.pointerMoved, windows: [RevealScene.fullScreenApp], pointer: RevealScene.topEdge)
        #expect(changed)
        #expect(state.revealedDisplayIDs == [1])
    }

    /// Reading the window list takes a while, and the pointer moves often.
    @Test func pointerMovingWithinTheMenuBarReadsNothing() {
        var state = MenuBarRevealState()
        state.handle(.pointerMoved, pointer: RevealScene.menuBar)

        let movedWithin = state.handle(
            .pointerMoved, windows: [RevealScene.fullScreenApp], pointer: CGPoint(x: 100, y: 1090))
        #expect(!movedWithin)
        #expect(state.coveredDisplayIDs.isEmpty)

        let movedOff = state.handle(.pointerMoved, windows: [RevealScene.fullScreenApp], pointer: RevealScene.elsewhere)
        #expect(movedOff)
        #expect(state.coveredDisplayIDs == [1])
    }

    /// A menu bar that hides automatically lets other windows reach the top too, so a
    /// full-screen app covers nothing there, but the menu bar still slides down over it.
    @Test func menuBarThatReservesNoSpaceIsNeverCovered() {
        let hidingMenuBar = MenuBarRevealState.Display(
            displayID: 1, bounds: RevealScene.display.bounds, frame: RevealScene.display.frame,
            menuBarFrame: RevealScene.display.menuBarFrame, reservesSpaceForMenuBar: false)
        var state = MenuBarRevealState()
        state.handle(
            .pointerMoved, displays: [hidingMenuBar], windows: [RevealScene.fullScreenApp], pointer: RevealScene.topEdge
        )

        #expect(state.coveredDisplayIDs.isEmpty)
        #expect(state.revealedDisplayIDs == [1])
    }

    /// macOS hides the Dock wherever an app in full screen covers the display, whether the menu
    /// bar takes space there or not, so the shape behind the Dock hears of it.
    @Test func reportsFullScreenAppsWhereTheMenuBarReservesNoSpace() {
        let hidingMenuBar = MenuBarRevealState.Display(
            displayID: 1, bounds: RevealScene.display.bounds, frame: RevealScene.display.frame,
            menuBarFrame: RevealScene.display.menuBarFrame, reservesSpaceForMenuBar: false)
        var state = MenuBarRevealState()

        let changed = state.handle(.pollTick, displays: [hidingMenuBar], windows: [RevealScene.fullScreenApp])

        #expect(changed)
        #expect(state.fullScreenDisplayIDs == [1])
        #expect(state.coveredDisplayIDs.isEmpty)
        #expect(state.revealedDisplayIDs.isEmpty)
        let changedWhileStill = state.handle(.pollTick, displays: [hidingMenuBar], windows: [RevealScene.fullScreenApp])
        #expect(!changedWhileStill)
        let changedOnLeaving = state.handle(.pollTick, displays: [hidingMenuBar], windows: [])
        #expect(changedOnLeaving)
        #expect(state.fullScreenDisplayIDs.isEmpty)
    }

    @Test func resetForgetsEverything() {
        var state = MenuBarRevealState()
        state.handle(.presentationOptionsChanged, windows: [RevealScene.fullScreenApp], pointer: RevealScene.topEdge)

        state.reset()

        #expect(state.coveredDisplayIDs.isEmpty)
        #expect(state.revealedDisplayIDs.isEmpty)
        #expect(!state.keepsReadingEveryFrame)
        // It forgot the pointer was on the top edge, so the same place counts as a move again.
        let changed = state.handle(
            .pointerMoved, at: 0.5, windows: [RevealScene.fullScreenApp], pointer: RevealScene.topEdge)
        #expect(changed)
        // And the burst, so a reading after it stops reading every frame.
        #expect(!state.keepsReadingEveryFrame)
    }
}
