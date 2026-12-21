import CoreGraphics
import Testing

@testable import NightbarCore

/// Which menu bars count as pulled down, from window lists as the window server gave them.
struct MenuBarRevealStateTests {
    private func revealed(
        windows: [OnScreenWindow], pointer: CGPoint = RevealScene.elsewhere,
        displays: [MenuBarRevealState.Display] = [RevealScene.display]
    ) -> Set<CGDirectDisplayID> {
        var state = MenuBarRevealState()
        state.handle(.readingRequested, displays: displays, windows: windows, pointer: pointer)
        return state.revealedDisplayIDs
    }

    @Test func menuBarDownOverFullScreenAppIsRevealed() {
        #expect(revealed(windows: [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp]) == [1])
    }

    /// The menu bar turns black as soon as it starts to slide in, not once it has settled.
    @Test func menuBarSlidingInIsRevealed() {
        #expect(revealed(windows: [RevealScene.menuBar(atY: -26), RevealScene.fullScreenApp]) == [1])
    }

    @Test func menuBarSlidOutOfViewIsNotRevealed() {
        #expect(revealed(windows: [RevealScene.menuBar(atY: -33), RevealScene.fullScreenApp]).isEmpty)
    }

    /// The window list shows the slide late, so the pointer on the top edge counts before the
    /// menu bar moves.
    @Test func pointerOnTopEdgeOfFullScreenAppRevealsAtOnce() {
        #expect(revealed(windows: [RevealScene.fullScreenApp], pointer: RevealScene.topEdge) == [1])
    }

    @Test func pointerOnTopEdgeOfDesktopDoesNotReveal() {
        #expect(
            revealed(windows: [RevealScene.menuBar(atY: 0), RevealScene.maximisedApp], pointer: RevealScene.topEdge)
                .isEmpty)
    }

    @Test func hiddenMenuBarIsNotRevealed() {
        #expect(revealed(windows: [RevealScene.fullScreenApp]).isEmpty)
    }

    @Test func menuBarOverDesktopIsNotRevealed() {
        #expect(revealed(windows: [RevealScene.menuBar(atY: 0), RevealScene.maximisedApp]).isEmpty)
    }

    /// Other apps draw windows at the menu bar's level too, such as MenuBarAgent while the menu
    /// bar slides.
    @Test func windowOfAnotherOwnerAtMenuBarLevelIsNotTheMenuBar() {
        let agent = OnScreenWindow(
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)), ownerName: "MenuBarAgent",
            bounds: CGRect(x: 0, y: 0, width: 1728, height: 33))

        #expect(revealed(windows: [agent, RevealScene.fullScreenApp]).isEmpty)
    }

    @Test func menuBarOfAnotherDisplayDoesNotCount() {
        let external = MenuBarRevealState.Display(
            displayID: 2, bounds: CGRect(x: 1728, y: 0, width: 2560, height: 1440),
            frame: CGRect(x: 1728, y: -323, width: 2560, height: 1440),
            menuBarFrame: CGRect(x: 1728, y: 1084, width: 2560, height: 33), reservesSpaceForMenuBar: true)

        #expect(
            revealed(
                windows: [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp],
                displays: [RevealScene.display, external])
                == [1])
    }
}

/// When the state reads the window list every frame.
struct MenuBarRevealStateReadingTests {
    private func keepsReading(
        after event: MenuBarRevealState.Event, windows: [OnScreenWindow] = [], pointer: CGPoint = RevealScene.elsewhere,
        reportsMenuBarWindowMoves: Bool = true
    ) -> Bool {
        var state = MenuBarRevealState()
        state.handle(event, windows: windows, pointer: pointer, reportsMenuBarWindowMoves: reportsMenuBarWindowMoves)
        return state.keepsReadingEveryFrame
    }

    @Test func readsNothingWhileIdle() {
        #expect(!keepsReading(after: .pollTick))
        #expect(!keepsReading(after: .pollTick, reportsMenuBarWindowMoves: false))
    }

    /// After a full-screen change, a Space change or a menu bar move.
    @Test func readsEveryFrameDuringABurst() {
        #expect(keepsReading(after: .presentationOptionsChanged))
        #expect(keepsReading(after: .activeSpaceChanged))
        #expect(keepsReading(after: .menuBarWindowMoved))
    }

    /// The window server reports each move of the menu bar, so a pulled-down menu bar that stays
    /// put needs no reading.
    @Test func waitsForMenuBarMovesWhenTheWindowServerReportsThem() {
        #expect(
            !keepsReading(
                after: .pollTick, windows: [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp],
                pointer: RevealScene.menuBar))
    }

    @Test func followsTheMenuBarEveryFrameWithoutReports() {
        #expect(
            keepsReading(
                after: .pollTick, windows: [RevealScene.menuBar(atY: 0), RevealScene.fullScreenApp],
                reportsMenuBarWindowMoves: false))
        #expect(
            keepsReading(
                after: .pointerMoved, windows: [RevealScene.fullScreenApp], pointer: RevealScene.menuBar,
                reportsMenuBarWindowMoves: false))
    }
}

/// A 1728 by 1117 screen with a 33 point menu bar, in AppKit coordinates.
struct PointerPlaceTests {
    private let screen = (
        frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        menuBarFrame: CGRect(x: 0, y: 1084, width: 1728, height: 33)
    )

    private func place(_ x: CGFloat, _ y: CGFloat) -> PointerPlace {
        PointerPlace.place(of: CGPoint(x: x, y: y), screens: [screen])
    }

    @Test func topRowIsTheTopEdge() {
        #expect(place(800, 1116.5) == .topEdge)
    }

    @Test func restOfTheMenuBarIsTheMenuBar() {
        #expect(place(800, 1100) == .menuBar)
        #expect(place(800, 1084) == .menuBar)
    }

    @Test func belowTheMenuBarIsElsewhere() {
        #expect(place(800, 1000) == .elsewhere)
    }

    @Test func besideTheScreenIsElsewhere() {
        #expect(place(1800, 1116.5) == .elsewhere)
    }
}
