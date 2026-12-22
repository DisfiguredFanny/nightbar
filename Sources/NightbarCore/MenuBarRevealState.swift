import CoreGraphics
import Foundation

/// Decides on which displays an app in full screen covers the menu bar, on which the menu bar is
/// pulled down over it, and when to read the window list, from events and what the screens showed
/// at each. `MenuBarRevealWatcher` feeds it from AppKit and the window server.
///
/// A full-screen app has macOS hide the menu bar. When the pointer reaches the top of the screen,
/// macOS slides the menu bar down over the app, with a slice of the wallpaper painted behind it,
/// so it no longer shows Nightbar's black strip. The window server reports each frame the menu bar
/// window moves (see `WindowServer`), so the state reads the window list then, and for
/// `slideSettleDuration` after, in case the list lags behind. It also reads it when the pointer
/// reaches or leaves a menu bar or a top edge, but not when it moves within one. Without those
/// reports it reads the window list every frame while a full-screen app shows and the pointer is
/// on a menu bar or a menu bar is pulled down, as that is when the menu bar can slide down or up.
///
/// The window list shows the menu bar moving a frame or two after the screen does, so the menu bar
/// counts as pulled down as soon as the pointer reaches the top edge of a full-screen app, before
/// macOS starts the slide. The menu bar then slides into black.
///
/// An app can also go full screen on a desktop, as VLC does by default, which changes no Space.
/// It has macOS hide the menu bar, though, which changes the presentation options of every app.
/// The app's window covers the screen a few frames later, so the state reads the window list
/// every frame for `burstDuration` after each change, and after a Space change. Otherwise it reads
/// it only when an event comes.
struct MenuBarRevealState {
    /// How long the state reads the window list every frame after the menu bar hides or shows for
    /// an app, or the Space changes: long enough for an app's full-screen animation.
    private static let burstDuration: TimeInterval = 1
    /// How long the state reads the window list every frame after the menu bar window last moved,
    /// so a list that lags behind the move cannot leave a stale reading.
    private static let slideSettleDuration: TimeInterval = 0.1

    /// The displays whose menu bar is pulled down over a full-screen app.
    private(set) var revealedDisplayIDs: Set<CGDirectDisplayID> = []

    /// The displays where an app in full screen covers a menu bar that otherwise takes space. A
    /// menu bar that hides automatically lets other windows reach the top too.
    private(set) var coveredDisplayIDs: Set<CGDirectDisplayID> = []

    /// Whether to read the window list every frame, with a `pollTick` event, from now on.
    private(set) var keepsReadingEveryFrame = false

    /// The displays an app in full screen covers, from the last read of the window list, whether
    /// their menu bar takes space or not. macOS hides the Dock on them.
    private(set) var fullScreenDisplayIDs: Set<CGDirectDisplayID> = []
    /// Where the pointer was at the last event that read the window list.
    private var pointerPlace = PointerPlace.elsewhere
    /// Until when the state reads the window list every frame.
    private var burstEnd = Date.distantPast

    /// Takes an event with what the screens showed at it, and reads the window list unless the
    /// event cannot change what it shows. Returns whether `revealedDisplayIDs`,
    /// `coveredDisplayIDs` or `fullScreenDisplayIDs` changed.
    mutating func handle(_ event: Event, _ snapshot: Snapshot) -> Bool {
        let place = PointerPlace.place(
            of: snapshot.pointerLocation, screens: snapshot.displays.map { ($0.frame, $0.menuBarFrame) })
        switch event {
        case .pointerMoved:
            guard place != pointerPlace else { return false }
        case .presentationOptionsChanged, .activeSpaceChanged:
            burstEnd = snapshot.now.addingTimeInterval(Self.burstDuration)
        case .menuBarWindowMoved:
            burstEnd = max(burstEnd, snapshot.now.addingTimeInterval(Self.slideSettleDuration))
        case .pollTick:
            break
        case .readingRequested:
            return readWindowList(snapshot)
        }
        pointerPlace = place
        let didChange = readWindowList(snapshot)
        keepsReadingEveryFrame = burstEnd > snapshot.now || (!snapshot.reportsMenuBarWindowMoves && canMenuBarSlide)
        return didChange
    }

    /// Whether a menu bar can slide down or up now: one is pulled down, or the pointer is on the
    /// menu bar of a full-screen app. A menu opened from a pulled-down menu bar keeps it down.
    private var canMenuBarSlide: Bool {
        !revealedDisplayIDs.isEmpty || (!fullScreenDisplayIDs.isEmpty && pointerPlace != .elsewhere)
    }

    /// Forgets everything it saw, as if no event had come yet.
    mutating func reset() {
        self = Self()
    }

    /// Reads the window list into `revealedDisplayIDs`, `coveredDisplayIDs` and
    /// `fullScreenDisplayIDs`. Returns whether any of them changed.
    ///
    /// The menu bar of a display counts as pulled down over a full-screen app, or about to be,
    /// when an app window covers the whole display, and the pointer is on its top edge or part of
    /// the menu bar window is on the display, also while it slides down or up.
    private mutating func readWindowList(_ snapshot: Snapshot) -> Bool {
        let windows = snapshot.readWindows()
        let fullScreen = snapshot.displays.filter { windows.showsFullScreenApp(onDisplay: $0.bounds) }
        let revealed = fullScreen.filter {
            PointerPlace.isOnTopEdge(snapshot.pointerLocation, of: $0.frame)
                || windows.showsMenuBar(onDisplay: $0.bounds)
        }
        let covered = fullScreen.filter(\.reservesSpaceForMenuBar)

        let fullScreenIDs = Set(fullScreen.map(\.displayID))
        let revealedIDs = Set(revealed.map(\.displayID))
        let coveredIDs = Set(covered.map(\.displayID))
        guard
            revealedIDs != revealedDisplayIDs || coveredIDs != coveredDisplayIDs
                || fullScreenIDs != fullScreenDisplayIDs
        else { return false }
        fullScreenDisplayIDs = fullScreenIDs
        revealedDisplayIDs = revealedIDs
        coveredDisplayIDs = coveredIDs
        return true
    }
}

// MARK: - Events and snapshots

extension MenuBarRevealState {
    /// Something that may change what the menu bars show over full-screen apps.
    enum Event {
        /// The pointer moved. The state reads the window list only when the pointer reached or
        /// left a menu bar or a top edge.
        case pointerMoved
        /// The active app hid or showed the menu bar, as an app going in or out of full screen does.
        case presentationOptionsChanged
        /// The user switched to another Space.
        case activeSpaceChanged
        /// The window server moved, showed or hid a menu bar window.
        case menuBarWindowMoved
        /// A frame passed while the state reads the window list every frame.
        case pollTick
        /// The sets need to match the windows on screen now. The state reads the window list and
        /// leaves the pointer place and `keepsReadingEveryFrame` as they were.
        case readingRequested
    }

    /// A display as the state needs it.
    struct Display {
        /// The Core Graphics ID of the display.
        let displayID: CGDirectDisplayID
        /// Where the display is in the window list's coordinates: from the top left of the main
        /// display, y downwards.
        let bounds: CGRect
        /// The screen's frame in the pointer's coordinates, AppKit's: from the bottom left of the
        /// main screen, y upwards.
        let frame: CGRect
        /// The band along the top of the screen where the menu bar sits, in AppKit coordinates.
        let menuBarFrame: CGRect
        /// Whether the menu bar takes space at the top of the screen. It takes none when it hides
        /// automatically.
        let reservesSpaceForMenuBar: Bool
    }

    /// What the screens showed at an event: one reading of the clock, the displays, the pointer
    /// and the window server.
    struct Snapshot {
        let now: Date
        let displays: [Display]
        /// Where the pointer is, in AppKit coordinates. Both where it is as far as pulling down a
        /// hidden menu bar goes and whether it is on the top edge of a display come from it.
        let pointerLocation: CGPoint
        /// Whether the window server reports each move of the menu bar windows.
        let reportsMenuBarWindowMoves: Bool
        /// Reads the windows on screen, which takes about 0.2 to 0.5 milliseconds.
        fileprivate let readWindows: () -> WindowSnapshot

        /// `windows` is read only when the state reads the window list, at most once, so a
        /// pointer move within a menu bar costs no read.
        init(
            now: Date, displays: [Display], pointerLocation: CGPoint,
            windows: @autoclosure @escaping () -> WindowSnapshot, reportsMenuBarWindowMoves: Bool
        ) {
            self.now = now
            self.displays = displays
            self.pointerLocation = pointerLocation
            self.readWindows = windows
            self.reportsMenuBarWindowMoves = reportsMenuBarWindowMoves
        }
    }
}

/// Where the pointer is, as far as pulling down a hidden menu bar goes.
enum PointerPlace {
    /// On the top row of points of a screen, where it pulls down a hidden menu bar.
    case topEdge
    /// On the menu bar of a screen, below its top row.
    case menuBar
    case elsewhere

    /// Where a point is among screens given by their frames and menu bar frames, in AppKit
    /// coordinates: from the bottom left of the main screen, y upwards.
    static func place(of point: CGPoint, screens: [(frame: CGRect, menuBarFrame: CGRect)]) -> Self {
        if screens.contains(where: { isOnTopEdge(point, of: $0.frame) }) { return .topEdge }
        let isOnMenuBar = screens.contains { screen in
            (screen.menuBarFrame.minX..<screen.menuBarFrame.maxX).contains(point.x)
                && (screen.menuBarFrame.minY...screen.menuBarFrame.maxY).contains(point.y)
        }
        return isOnMenuBar ? .menuBar : .elsewhere
    }

    /// Whether a point is on the top row of points of a screen, where it pulls down a hidden menu bar.
    static func isOnTopEdge(_ point: CGPoint, of screenFrame: CGRect) -> Bool {
        (screenFrame.minX..<screenFrame.maxX).contains(point.x) && point.y >= screenFrame.maxY - 1
    }
}
