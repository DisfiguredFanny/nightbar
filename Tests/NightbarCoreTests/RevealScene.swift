import CoreGraphics
import Foundation

@testable import NightbarCore

/// A 1728 by 1117 main display with a 33 point menu bar, where its bounds and its frame agree, and
/// the windows VLC showed on it while it played a video in full screen.
enum RevealScene {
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
}

extension MenuBarRevealState {
    /// Handles an event `seconds` after a fixed moment, with what the scene shows then.
    @discardableResult
    mutating func handle(
        _ event: Event, at seconds: TimeInterval = 0, displays: [Display] = [RevealScene.display],
        windows: [OnScreenWindow] = [], pointer: CGPoint = RevealScene.elsewhere,
        reportsMenuBarWindowMoves: Bool = true
    ) -> Bool {
        handle(
            event,
            Snapshot(
                now: Date(timeIntervalSinceReferenceDate: seconds), displays: displays, pointerLocation: pointer,
                windows: WindowSnapshot(windows: windows), reportsMenuBarWindowMoves: reportsMenuBarWindowMoves))
    }
}
