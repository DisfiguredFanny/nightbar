import CoreGraphics
import Testing

@testable import NightbarCore

/// Window lists as the window server gave them while VLC played a video in full screen.
@MainActor
struct MenuBarRevealWatcherTests {
    private let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    private let fullScreenApp = OnScreenWindow(
        layer: 0, ownerName: "VLC", bounds: CGRect(x: 0, y: 0, width: 1728, height: 1117))
    private let maximisedApp = OnScreenWindow(
        layer: 0, ownerName: "VLC", bounds: CGRect(x: 0, y: 33, width: 1728, height: 1084))

    private func revealed(
        displayBounds: CGRect, windows: [OnScreenWindow], isPointerAtTopEdge: Bool = false
    ) -> Bool {
        MenuBarRevealWatcher.isMenuBarRevealed(
            displayBounds: displayBounds, windows: windows, isPointerAtTopEdge: isPointerAtTopEdge)
    }

    private func menuBar(atY y: CGFloat) -> OnScreenWindow {
        OnScreenWindow(
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)), ownerName: OnScreenWindow.windowServerOwner,
            bounds: CGRect(x: 0, y: y, width: 1728, height: 33))
    }

    @Test func menuBarDownOverFullScreenAppIsRevealed() {
        #expect(
            revealed(displayBounds: display, windows: [menuBar(atY: 0), fullScreenApp]))
    }

    /// The menu bar turns black as soon as it starts to slide in, not once it has settled.
    @Test func menuBarSlidingInIsRevealed() {
        #expect(
            revealed(displayBounds: display, windows: [menuBar(atY: -26), fullScreenApp]))
    }

    @Test func menuBarSlidOutOfViewIsNotRevealed() {
        #expect(
            !revealed(
                displayBounds: display, windows: [menuBar(atY: -33), fullScreenApp]))
    }

    /// The window list shows the slide late, so the pointer on the top edge counts before the
    /// menu bar moves.
    @Test func pointerOnTopEdgeOfFullScreenAppRevealsAtOnce() {
        #expect(revealed(displayBounds: display, windows: [fullScreenApp], isPointerAtTopEdge: true))
    }

    @Test func pointerOnTopEdgeOfDesktopDoesNotReveal() {
        #expect(!revealed(displayBounds: display, windows: [menuBar(atY: 0), maximisedApp], isPointerAtTopEdge: true))
    }

    @Test func hiddenMenuBarIsNotRevealed() {
        #expect(!revealed(displayBounds: display, windows: [fullScreenApp]))
    }

    @Test func menuBarOverDesktopIsNotRevealed() {
        #expect(
            !revealed(displayBounds: display, windows: [menuBar(atY: 0), maximisedApp]))
    }

    /// Other apps draw windows at the menu bar's level too, such as MenuBarAgent while the menu
    /// bar slides.
    @Test func windowOfAnotherOwnerAtMenuBarLevelIsNotTheMenuBar() {
        let agent = OnScreenWindow(
            layer: Int(CGWindowLevelForKey(.mainMenuWindow)), ownerName: "MenuBarAgent",
            bounds: CGRect(x: 0, y: 0, width: 1728, height: 33))

        #expect(!revealed(displayBounds: display, windows: [agent, fullScreenApp]))
    }

    @Test func menuBarOfAnotherDisplayDoesNotCount() {
        let external = CGRect(x: 1728, y: 0, width: 2560, height: 1440)

        #expect(
            !revealed(displayBounds: external, windows: [menuBar(atY: 0), fullScreenApp]))
    }
}
