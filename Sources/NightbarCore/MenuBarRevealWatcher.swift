import AppKit

/// Reports on which displays an app in full screen covers the screen, and on which the menu bar
/// is pulled down over it.
///
/// A full-screen app has macOS hide the menu bar. When the pointer reaches the top of the screen,
/// macOS slides the menu bar down over the app, with a slice of the wallpaper painted behind it,
/// so it no longer shows Nightbar's black strip. macOS posts no notification for this, but the
/// window server reports each frame the menu bar window moves (see `MenuBarWindowEvents`), so the
/// watcher reads the window list then, and for a few frames after, in case the list lags behind.
/// It also reads it when the pointer reaches or leaves a menu bar or a top edge. A read takes
/// about 0.2 to 0.5 milliseconds. Without those reports it reads the window list every frame
/// while a full-screen app shows and the pointer is on a menu bar or a menu bar is pulled down,
/// as that is when the menu bar can slide down or up.
///
/// The window list shows the menu bar moving a frame or two after the screen does, so the menu bar
/// counts as pulled down as soon as the pointer reaches the top edge of a full-screen app, before
/// macOS starts the slide. The menu bar then slides into black.
///
/// An app can also go full screen on a desktop, as VLC does by default, which changes no Space.
/// It has macOS hide the menu bar, though, and macOS then changes
/// `currentSystemPresentationOptions` in every app, which key-value observing reports, also when
/// the app goes full screen from the keyboard. The app's window covers the screen a few frames
/// later, so the watcher reads the window list every frame for a second after each change, and
/// after a Space change. Otherwise it does not read it at all.
@MainActor
final class MenuBarRevealWatcher {
    /// One frame at 60 Hz, so the menu bar is black from the first frames of its slide.
    private static let pollInterval: TimeInterval = 1.0 / 60
    /// How long the watcher reads the window list every frame after the menu bar hides or shows
    /// for an app, or the Space changes: long enough for an app's full-screen animation.
    private static let burstDuration: TimeInterval = 1
    /// How long the watcher reads the window list every frame after the menu bar window last
    /// moved, so a list that lags behind the move cannot leave a stale reading.
    private static let slideSettleDuration: TimeInterval = 0.1

    private let onChange: () -> Void
    private var pointerMonitor: Any?
    private var pollTimer: Timer?
    private var presentationObservation: NSKeyValueObservation?
    private var spaceObserver: NSObjectProtocol?
    private var menuBarWindowObserver: NSObjectProtocol?
    /// Where the pointer was when it last moved.
    private var pointerPlace = PointerPlace.elsewhere
    /// Until when the watcher reads the window list every frame.
    private var burstEnd = Date.distantPast

    /// The displays an app in full screen covers, from the last read of the window list.
    private var fullScreenDisplayIDs: Set<CGDirectDisplayID> = []

    /// The displays whose menu bar is pulled down over a full-screen app.
    private(set) var revealedDisplayIDs: Set<CGDirectDisplayID> = []

    /// The displays where an app in full screen covers a menu bar that otherwise takes space. A
    /// menu bar that hides automatically lets other windows reach the top too.
    private(set) var coveredDisplayIDs: Set<CGDirectDisplayID> = []

    /// `onChange` is called each time `revealedDisplayIDs` or `coveredDisplayIDs` change.
    init(onChange: @escaping () -> Void) {
        self.onChange = onChange
    }

    /// Starts following the pointer and the full-screen apps. Watching the pointer and the
    /// presentation options of other apps needs no permission.
    func start() {
        guard pointerMonitor == nil else { return }
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            // AppKit calls global event monitors on the main thread.
            MainActor.assumeIsolated { self?.pointerDidMove() }
        }
        presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            // Key-value observing reports on the thread that made the change.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.readEveryFrameForAWhile() } }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.readEveryFrameForAWhile() }
        }
        menuBarWindowObserver = NotificationCenter.default.addObserver(
            forName: .menuBarWindowDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.menuBarWindowDidChange() }
        }
        MenuBarWindowEvents.watch()
        readWindowList()
    }

    /// Stops following the pointer and the full-screen apps, and forgets what it saw.
    func stop() {
        if let pointerMonitor {
            NSEvent.removeMonitor(pointerMonitor)
        }
        pointerMonitor = nil
        presentationObservation = nil
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
        spaceObserver = nil
        if let menuBarWindowObserver {
            NotificationCenter.default.removeObserver(menuBarWindowObserver)
        }
        menuBarWindowObserver = nil
        pointerPlace = .elsewhere
        burstEnd = .distantPast
        pollTimer?.invalidate()
        pollTimer = nil
        fullScreenDisplayIDs = []
        revealedDisplayIDs = []
        coveredDisplayIDs = []
    }

    /// Whether the menu bar of a display is pulled down over a full-screen app, or about to be: an
    /// app window covers the whole display, and the pointer is on its top edge or part of the menu
    /// bar window is on the display, also while it slides down or up.
    static func isMenuBarRevealed(displayBounds: CGRect, windows: [OnScreenWindow], isPointerAtTopEdge: Bool) -> Bool {
        guard FullScreenDetection.showsFullScreenWindow(displayBounds: displayBounds, windows: windows) else {
            return false
        }
        return isPointerAtTopEdge
            || windows.contains { $0.isMenuBar(of: displayBounds) && $0.bounds.intersects(displayBounds) }
    }

    /// Whether to keep reading the window list every frame: during a burst, and, without reports
    /// on the menu bar window, while a menu bar is pulled down or the pointer is on the menu bar
    /// of a full-screen app. A menu opened from a pulled-down menu bar keeps it down.
    static func keepsReadingEveryFrame(
        isBurstRunning: Bool, hasMenuBarWindowEvents: Bool, isAnyMenuBarRevealed: Bool,
        isPointerOnMenuBarOfFullScreenApp: Bool
    ) -> Bool {
        isBurstRunning || (!hasMenuBarWindowEvents && (isAnyMenuBarRevealed || isPointerOnMenuBarOfFullScreenApp))
    }

    /// Reads the window list when the pointer reaches or leaves a menu bar or a top edge. On a
    /// top edge the menu bar counts as pulled down at once, rather than at the next reading.
    private func pointerDidMove() {
        let place = PointerPlace.current
        guard place != pointerPlace else { return }
        pointerPlace = place
        poll()
    }

    /// Reads the window list every frame for `burstDuration`, as an app may now go in or out of
    /// full screen. The menu bar may have a new window by now.
    private func readEveryFrameForAWhile() {
        burstEnd = Date(timeIntervalSinceNow: Self.burstDuration)
        MenuBarWindowEvents.watch()
        poll()
    }

    /// Reads the window list as the menu bar window moves, and for `slideSettleDuration` after.
    private func menuBarWindowDidChange() {
        burstEnd = max(burstEnd, Date(timeIntervalSinceNow: Self.slideSettleDuration))
        poll()
    }

    /// Reads the window list now, and keeps reading it every frame as long as
    /// `keepsReadingEveryFrame` says.
    private func poll() {
        readWindowList()
        let keepsReading = Self.keepsReadingEveryFrame(
            isBurstRunning: burstEnd.timeIntervalSinceNow > 0, hasMenuBarWindowEvents: MenuBarWindowEvents.isAvailable,
            isAnyMenuBarRevealed: !revealedDisplayIDs.isEmpty,
            isPointerOnMenuBarOfFullScreenApp: !fullScreenDisplayIDs.isEmpty && pointerPlace != .elsewhere)
        if keepsReading, pollTimer == nil {
            pollTimer = Self.startTimer(interval: Self.pollInterval) { [weak self] in self?.poll() }
        } else if !keepsReading {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    /// A screen with the id and bounds of its display.
    private struct Display {
        let screen: NSScreen
        let displayID: CGDirectDisplayID
        let bounds: CGRect
    }

    /// Reads the window list into `revealedDisplayIDs` and `coveredDisplayIDs`, and calls
    /// `onChange` when either changed. Call it to be sure they match the windows on screen now.
    func readWindowList() {
        let windows = OnScreenWindow.all()
        let displays = NSScreen.screens.compactMap { screen in
            screen.displayID.map { Display(screen: screen, displayID: $0, bounds: CGDisplayBounds($0)) }
        }
        let fullScreen = displays.filter {
            FullScreenDetection.showsFullScreenWindow(displayBounds: $0.bounds, windows: windows)
        }
        let revealed = fullScreen.filter {
            Self.isMenuBarRevealed(
                displayBounds: $0.bounds, windows: windows, isPointerAtTopEdge: Self.isPointerAtTopEdge(of: $0.screen))
        }
        let covered = fullScreen.filter(\.screen.reservesSpaceForMenuBar)

        fullScreenDisplayIDs = Set(fullScreen.map(\.displayID))
        let revealedIDs = Set(revealed.map(\.displayID))
        let coveredIDs = Set(covered.map(\.displayID))
        guard revealedIDs != revealedDisplayIDs || coveredIDs != coveredDisplayIDs else { return }
        revealedDisplayIDs = revealedIDs
        coveredDisplayIDs = coveredIDs
        onChange()
    }

    /// A repeating timer on the main run loop that also fires while a menu of Nightbar's is open.
    private static func startTimer(interval: TimeInterval, action: @escaping @MainActor () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            // A timer on the main run loop fires on the main thread.
            MainActor.assumeIsolated { action() }
        }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }

    /// Whether the pointer is on the top row of points of a screen, where it pulls down a hidden menu bar.
    private static func isPointerAtTopEdge(of screen: NSScreen) -> Bool {
        PointerPlace.isOnTopEdge(NSEvent.mouseLocation, of: screen.frame)
    }
}

/// Where the pointer is, as far as pulling down a hidden menu bar goes.
enum PointerPlace {
    /// On the top row of points of a screen, where it pulls down a hidden menu bar.
    case topEdge
    /// On the menu bar of a screen, below its top row.
    case menuBar
    case elsewhere

    /// Where the pointer is now.
    @MainActor
    static var current: Self {
        place(of: NSEvent.mouseLocation, screens: NSScreen.screens.map { ($0.frame, $0.menuBarFrame) })
    }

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

    static func isOnTopEdge(_ point: CGPoint, of screenFrame: CGRect) -> Bool {
        (screenFrame.minX..<screenFrame.maxX).contains(point.x) && point.y >= screenFrame.maxY - 1
    }
}
