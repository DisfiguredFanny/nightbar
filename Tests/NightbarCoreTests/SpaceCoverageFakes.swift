import CoreGraphics

@testable import NightbarCore

/// Stands in for a screen: only its display, which is all `SpaceCoverage` reads.
struct FakeScreen: CoverableScreen {
    let displayID: CGDirectDisplayID?
}

/// Stands in for a screen overlay: records what `SpaceCoverage` tells it. The `FakeWindowServer`
/// that made it keeps its Space.
@MainActor
final class FakeOverlay: SpaceOverlay {
    let displayID: CGDirectDisplayID?
    let kind: SpaceKind
    private unowned let windowServer: FakeWindowServer

    /// Each time it was told whether an app in full screen covers its screen, in order.
    private(set) var toldCovered: [Bool] = []
    /// Each time it was told whether the menu bar is pulled down over a full-screen app, in order.
    private(set) var toldRevealed: [Bool] = []
    /// How many times it was given the behaviour of its Space.
    private(set) var behaviorUpdateCount = 0
    private(set) var shading: MenuBarShading?
    private(set) var colors: MenuBarColors?
    private(set) var isClosed = false

    init(displayID: CGDirectDisplayID?, kind: SpaceKind, windowServer: FakeWindowServer) {
        self.displayID = displayID
        self.kind = kind
        self.windowServer = windowServer
    }

    var isOnActiveSpace: Bool {
        windowServer.isOnActiveSpace(self)
    }

    func spaceID(in _: any WindowServer) -> SpaceID? {
        windowServer.space(of: self)
    }

    func setCoveredByFullScreenApp(_ isCovered: Bool) {
        toldCovered.append(isCovered)
    }

    func setMenuBarRevealed(_ isRevealed: Bool) {
        toldRevealed.append(isRevealed)
    }

    func setShading(_ shading: MenuBarShading) {
        self.shading = shading
    }

    func setColors(_ colors: MenuBarColors) {
        self.colors = colors
    }

    func updateBehavior() {
        behaviorUpdateCount += 1
    }

    func close() {
        isClosed = true
    }
}

/// Stands in for the reveal watcher. What a test puts on screen counts from the next reading of
/// the window list, which calls `onChange` when it changed what the watcher reports, as the
/// watcher does.
@MainActor
final class FakeFullScreenApps: FullScreenAppWatching {
    private(set) var coveredDisplayIDs: Set<CGDirectDisplayID> = []
    private(set) var revealedDisplayIDs: Set<CGDirectDisplayID> = []
    /// The displays an app in full screen covers on screen now.
    var coveredOnScreen: Set<CGDirectDisplayID> = []
    /// The displays whose menu bar is pulled down on screen now.
    var revealedOnScreen: Set<CGDirectDisplayID> = []
    var onChange: @MainActor () -> Void = {}
    /// How many times the window list was read.
    private(set) var readCount = 0

    func readWindowList() {
        readCount += 1
        guard coveredOnScreen != coveredDisplayIDs || revealedOnScreen != revealedDisplayIDs else { return }
        coveredDisplayIDs = coveredOnScreen
        revealedDisplayIDs = revealedOnScreen
        onChange()
    }
}
