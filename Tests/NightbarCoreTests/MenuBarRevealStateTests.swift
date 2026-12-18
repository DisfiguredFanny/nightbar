import CoreGraphics
import Foundation
import Testing

@testable import NightbarCore

/// A 1728 by 1117 main display with a 33 point menu bar, where its bounds and its frame agree, and
/// the windows VLC showed on it while it played a video in full screen.
private enum Scene {
    static let display = MenuBarRevealState.Display(
        displayID: 1, bounds: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        frame: CGRect(x: 0, y: 0, width: 1728, height: 1117),
        menuBarFrame: CGRect(x: 0, y: 1084, width: 1728, height: 33), reservesSpaceForMenuBar: true)
    static let fullScreenApp = OnScreenWindow(
        layer: 0, ownerName: "VLC", bounds: CGRect(x: 0, y: 0, width: 1728, height: 1117))
    static let maximisedApp = OnScreenWindow(
        layer: 0, ownerName: "VLC", bounds: CGRect(x: 0, y: 33, width: 1728, height: 1084))

    /// Points in AppKit coordinates on the top edge, the rest of the menu bar, and below it.
    static let topEdge = CGPoint(x: 800, y: 1116.5)
    static let menuBar = CGPoint(x: 800, y: 1100)
    static let elsewhere = CGPoint(x: 800, y: 500)

    static func menuBar(atY y: CGFloat) -> OnScreenWindow {
        OnScreenWindow(
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)), ownerName: OnScreenWindow.windowServerOwner,
            bounds: CGRect(x: 0, y: y, width: 1728, height: 33))
    }

    /// What the screens show `seconds` after a fixed moment.
    static func snapshot(
        at seconds: TimeInterval = 0, displays: [MenuBarRevealState.Display] = [display],
        windows: [OnScreenWindow] = [], pointer: CGPoint = elsewhere, reportsMenuBarWindowMoves: Bool = true
    ) -> MenuBarRevealState.Snapshot {
        MenuBarRevealState.Snapshot(
            now: Date(timeIntervalSinceReferenceDate: seconds), displays: displays, pointerLocation: pointer,
            windows: WindowSnapshot(windows: windows), reportsMenuBarWindowMoves: reportsMenuBarWindowMoves)
    }
}

/// Which menu bars count as pulled down, from window lists as the window server gave them.
struct MenuBarRevealStateTests {
    private func revealed(
        windows: [OnScreenWindow], pointer: CGPoint = Scene.elsewhere,
        displays: [MenuBarRevealState.Display] = [Scene.display]
    ) -> Set<CGDirectDisplayID> {
        var state = MenuBarRevealState()
        _ = state.handle(.readingRequested, Scene.snapshot(displays: displays, windows: windows, pointer: pointer))
        return state.revealedDisplayIDs
    }

    @Test func menuBarDownOverFullScreenAppIsRevealed() {
        #expect(revealed(windows: [Scene.menuBar(atY: 0), Scene.fullScreenApp]) == [1])
    }

    /// The menu bar turns black as soon as it starts to slide in, not once it has settled.
    @Test func menuBarSlidingInIsRevealed() {
        #expect(revealed(windows: [Scene.menuBar(atY: -26), Scene.fullScreenApp]) == [1])
    }

    @Test func menuBarSlidOutOfViewIsNotRevealed() {
        #expect(revealed(windows: [Scene.menuBar(atY: -33), Scene.fullScreenApp]).isEmpty)
    }

    /// The window list shows the slide late, so the pointer on the top edge counts before the
    /// menu bar moves.
    @Test func pointerOnTopEdgeOfFullScreenAppRevealsAtOnce() {
        #expect(revealed(windows: [Scene.fullScreenApp], pointer: Scene.topEdge) == [1])
    }

    @Test func pointerOnTopEdgeOfDesktopDoesNotReveal() {
        #expect(revealed(windows: [Scene.menuBar(atY: 0), Scene.maximisedApp], pointer: Scene.topEdge).isEmpty)
    }

    @Test func hiddenMenuBarIsNotRevealed() {
        #expect(revealed(windows: [Scene.fullScreenApp]).isEmpty)
    }

    @Test func menuBarOverDesktopIsNotRevealed() {
        #expect(revealed(windows: [Scene.menuBar(atY: 0), Scene.maximisedApp]).isEmpty)
    }

    /// Other apps draw windows at the menu bar's level too, such as MenuBarAgent while the menu
    /// bar slides.
    @Test func windowOfAnotherOwnerAtMenuBarLevelIsNotTheMenuBar() {
        let agent = OnScreenWindow(
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)), ownerName: "MenuBarAgent",
            bounds: CGRect(x: 0, y: 0, width: 1728, height: 33))

        #expect(revealed(windows: [agent, Scene.fullScreenApp]).isEmpty)
    }

    @Test func menuBarOfAnotherDisplayDoesNotCount() {
        let external = MenuBarRevealState.Display(
            displayID: 2, bounds: CGRect(x: 1728, y: 0, width: 2560, height: 1440),
            frame: CGRect(x: 1728, y: -323, width: 2560, height: 1440),
            menuBarFrame: CGRect(x: 1728, y: 1084, width: 2560, height: 33), reservesSpaceForMenuBar: true)

        #expect(
            revealed(windows: [Scene.menuBar(atY: 0), Scene.fullScreenApp], displays: [Scene.display, external])
                == [1])
    }
}

/// When the state reads the window list every frame.
struct MenuBarRevealStateReadingTests {
    private func keepsReading(
        after event: MenuBarRevealState.Event, windows: [OnScreenWindow] = [], pointer: CGPoint = Scene.elsewhere,
        reportsMenuBarWindowMoves: Bool = true
    ) -> Bool {
        var state = MenuBarRevealState()
        _ = state.handle(
            event,
            Scene.snapshot(windows: windows, pointer: pointer, reportsMenuBarWindowMoves: reportsMenuBarWindowMoves))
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
                after: .pollTick, windows: [Scene.menuBar(atY: 0), Scene.fullScreenApp], pointer: Scene.menuBar))
    }

    @Test func followsTheMenuBarEveryFrameWithoutReports() {
        #expect(
            keepsReading(
                after: .pollTick, windows: [Scene.menuBar(atY: 0), Scene.fullScreenApp],
                reportsMenuBarWindowMoves: false))
        #expect(
            keepsReading(
                after: .pointerMoved, windows: [Scene.fullScreenApp], pointer: Scene.menuBar,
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
