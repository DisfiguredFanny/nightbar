import AppKit

/// Gives each screen's active Space and each of its other desktops exactly one overlay, and tells
/// the overlays what they need to draw the menu bar of their Space.
///
/// Desktops get their overlays ahead of time, so the menu bar already has its colors while the
/// user swipes to a desktop for the first time. A Space of a full-screen app gets its overlay when
/// it becomes active. Without SkyLight the window server lists no Spaces (see `WindowServer`), so
/// every Space counts as a desktop and gets its overlay the first time it becomes active, as AppKit
/// can only put a window on the active Space.
///
/// When the user removes a Space, or leaves a full-screen app, macOS moves the windows of that
/// Space to another one, which then has two overlays. Only the first one made for that kind of
/// Space stays: two contrast layers would remap the menu bar twice, and an overlay from a
/// full-screen Space lacks the corners.
///
/// It reads the screens' Spaces from the window server, has overlays made by `makeOverlay`, and
/// learns about full-screen apps from a `FullScreenAppWatching`, so it can be tested without
/// SkyLight, real windows or the reveal watcher.
@MainActor
final class SpaceCoverage<Screen: CoverableScreen> {
    /// Makes the overlay of a screen for a kind of Space, on the active Space or on the Space given.
    typealias MakeOverlay = @MainActor (_ screen: Screen, _ kind: SpaceKind, _ space: SpaceID?) -> any SpaceOverlay

    private let windowServer: any WindowServer
    private let fullScreenApps: any FullScreenAppWatching
    private let makeOverlay: MakeOverlay
    private var overlays: [any SpaceOverlay] = []
    /// Whether `cover` has the watcher read the window list now. It tells the overlays itself
    /// right after, so `fullScreenAppsDidChange` leaves them alone meanwhile.
    private var isReadingWindowList = false

    init(
        windowServer: any WindowServer, fullScreenApps: any FullScreenAppWatching,
        makeOverlay: @escaping MakeOverlay
    ) {
        self.windowServer = windowServer
        self.fullScreenApps = fullScreenApps
        self.makeOverlay = makeOverlay
    }

    /// Gives the active Space and the other desktops of every screen exactly one overlay, gives
    /// each overlay the behaviour of its Space, and tells them about full-screen apps. Call it
    /// whenever the screens or their Spaces change.
    func cover(_ screens: [Screen]) {
        let spacesByDisplay = windowServer.spaces(ofDisplays: screens.compactMap(\.displayID))
        for screen in screens {
            let spaces = screen.displayID.flatMap { spacesByDisplay?[$0] }
            coverActiveSpace(of: screen, spaces)
            if let spaces {
                coverOtherDesktops(of: screen, spaces)
            }
        }
        for overlay in overlays {
            overlay.updateBehavior()
        }
        readWindowListAndApplyFullScreenApps()
    }

    /// Closes the overlays of every Space.
    func closeOverlays() {
        removeOverlays(overlays)
    }

    /// Tells the overlays what the watcher now reports about full-screen apps.
    func fullScreenAppsDidChange() {
        guard !isReadingWindowList else { return }
        applyFullScreenApps()
    }

    /// Remaps every overlay for the greys macOS now draws the menu bar in.
    func setShading(_ shading: MenuBarShading) {
        for overlay in overlays {
            overlay.setShading(shading)
        }
    }

    /// Draws the menu bar in `colors` on every Space.
    func setColors(_ colors: MenuBarColors) {
        for overlay in overlays {
            overlay.setColors(colors)
        }
    }

    /// The kind of the active Space comes from the window server. Without SkyLight every Space
    /// counts as a desktop, and its overlay hides its corners and contrast layer while an app in
    /// full screen covers the screen (see `MenuBarRevealWatcher`), so it never keeps a kind that
    /// stopped being true.
    private func coverActiveSpace(of screen: Screen, _ spaces: DisplaySpaces?) {
        let activeOverlays = overlays.filter { $0.displayID == screen.displayID && $0.isOnActiveSpace }
        let kind = spaces?.currentSpaceKind ?? .desktop
        guard !keepOneOverlay(of: kind, among: activeOverlays) else { return }

        overlays.append(makeOverlay(screen, kind, nil))
    }

    /// Covers the desktops the screen does not show now, so they have their colors before the user
    /// first swipes to them. The active Space is left to `coverActiveSpace`.
    ///
    /// Asks the window server for the Space of each of the screen's overlays once, not once per
    /// desktop. An overlay removed on the way was on the desktop just covered, so it is never
    /// among the overlays of a later one.
    private func coverOtherDesktops(of screen: Screen, _ spaces: DisplaySpaces) {
        let overlaysBySpace = Dictionary(grouping: overlays.filter { $0.displayID == screen.displayID }) {
            $0.spaceID(in: windowServer)
        }
        for space in spaces.desktopIDs where space != spaces.currentSpaceID {
            guard !keepOneOverlay(of: .desktop, among: overlaysBySpace[space] ?? []) else { continue }

            overlays.append(makeOverlay(screen, .desktop, space))
        }
    }

    /// Keeps the first of the overlays made for this kind of Space and removes all others. Returns
    /// false when none was made for it, so the Space needs a new one.
    private func keepOneOverlay(of kind: SpaceKind, among spaceOverlays: [any SpaceOverlay]) -> Bool {
        let kept = spaceOverlays.first { $0.kind == kind }
        removeOverlays(spaceOverlays.filter { $0 !== kept })
        return kept != nil
    }

    /// The watcher may not have read the window list since the Space changed. A reading from the
    /// Space before would hide the new Space's contrast layer, or show it over an app. So it reads
    /// the list first, and then the overlays are told once, whether the reading changed or not.
    private func readWindowListAndApplyFullScreenApps() {
        isReadingWindowList = true
        fullScreenApps.readWindowList()
        isReadingWindowList = false
        applyFullScreenApps()
    }

    /// Tells the overlays on the active Spaces whether an app in full screen covers their screen,
    /// and whether their menu bar is pulled down over it. Overlays of other Spaces keep whether an
    /// app covered their screen when it last showed, so they slide back in without corners over
    /// the app, and their menu bar is not pulled down.
    private func applyFullScreenApps() {
        let covered = fullScreenApps.coveredDisplayIDs
        let revealed = fullScreenApps.revealedDisplayIDs
        for overlay in overlays {
            guard overlay.isOnActiveSpace, let displayID = overlay.displayID else {
                overlay.setMenuBarRevealed(false)
                continue
            }
            overlay.setCoveredByFullScreenApp(covered.contains(displayID))
            overlay.setMenuBarRevealed(revealed.contains(displayID))
        }
    }

    private func removeOverlays(_ removed: [any SpaceOverlay]) {
        for overlay in removed {
            overlay.close()
        }
        overlays.removeAll { overlay in removed.contains { $0 === overlay } }
    }
}

// MARK: - Seams

/// A screen as `SpaceCoverage` sees it: the display it shows. `NSScreen` in the app.
@MainActor
protocol CoverableScreen {
    /// The Core Graphics ID of the display, or nil when macOS does not report one.
    var displayID: CGDirectDisplayID? { get }
}

extension NSScreen: CoverableScreen {}

/// The windows that draw the menu bar of one screen on one Space, as `SpaceCoverage` uses them.
/// `ScreenOverlay` in the app.
@MainActor
protocol SpaceOverlay: AnyObject {
    /// The display of the screen the overlay was made for.
    var displayID: CGDirectDisplayID? { get }
    /// The kind of Space the overlay was made for.
    var kind: SpaceKind { get }
    /// Whether the overlay is on the Space its screen shows now.
    var isOnActiveSpace: Bool { get }

    /// The Space the overlay is on, or nil when the window server does not tell.
    func spaceID(in windowServer: any WindowServer) -> SpaceID?
    /// Whether an app in full screen covers the overlay's screen.
    func setCoveredByFullScreenApp(_ isCovered: Bool)
    /// Whether the menu bar is pulled down over a full-screen app.
    func setMenuBarRevealed(_ isRevealed: Bool)
    /// The greys macOS draws the menu bar in.
    func setShading(_ shading: MenuBarShading)
    /// The colors to draw the menu bar in.
    func setColors(_ colors: MenuBarColors)
    /// Gives the overlay the behaviour of its Space, shown or not. Called after every change of Space.
    func updateBehavior()
    /// Hides the overlay for good.
    func close()
}

/// What `SpaceCoverage` needs to know about full-screen apps. `MenuBarRevealWatcher` in the app.
@MainActor
protocol FullScreenAppWatching: AnyObject {
    /// The displays where an app in full screen covers a menu bar that otherwise takes space.
    var coveredDisplayIDs: Set<CGDirectDisplayID> { get }
    /// The displays whose menu bar is pulled down over a full-screen app.
    var revealedDisplayIDs: Set<CGDirectDisplayID> { get }

    /// Reads the window list, so the displays above match the windows on screen now.
    func readWindowList()
}

extension MenuBarRevealWatcher: FullScreenAppWatching {}
