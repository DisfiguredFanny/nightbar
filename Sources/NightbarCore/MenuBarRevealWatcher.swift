import AppKit

/// Reports on which displays an app in full screen covers the screen, and on which the menu bar
/// is pulled down over it.
///
/// A full-screen app has macOS hide the menu bar. When the pointer reaches the top of the screen,
/// macOS slides the menu bar down over the app, with a slice of the wallpaper painted behind it,
/// so it no longer shows Nightbar's black strip. macOS posts no notification for this, so the
/// watcher reads the window list. It reads it every frame while a full-screen app shows and the
/// pointer is on a menu bar or a menu bar is pulled down, as that is when the menu bar can slide
/// down or up. A read takes about 0.2 to 0.5 milliseconds.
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

    private let onChange: () -> Void
    private var pointerMonitor: Any?
    private var pollTimer: Timer?
    private var presentationObservation: NSKeyValueObservation?
    private var spaceObserver: NSObjectProtocol?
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

    /// Starts reading the window list every frame once the pointer is on a menu bar while a
    /// full-screen app shows, and reads it at once when the pointer reaches a top edge, rather
    /// than at the next tick.
    private func pointerDidMove() {
        guard !fullScreenDisplayIDs.isEmpty, Self.isPointerOnMenuBar else { return }
        guard pollTimer == nil || NSScreen.screens.contains(where: Self.isPointerAtTopEdge) else { return }
        readEveryFrame()
    }

    /// Reads the window list every frame for `burstDuration`, as an app may now go in or out of
    /// full screen.
    private func readEveryFrameForAWhile() {
        burstEnd = Date(timeIntervalSinceNow: Self.burstDuration)
        readEveryFrame()
    }

    /// Reads the window list now, and every frame from now on until `poll` stops it.
    private func readEveryFrame() {
        if pollTimer == nil {
            pollTimer = Self.startTimer(interval: Self.pollInterval) { [weak self] in self?.poll() }
        }
        poll()
    }

    /// Reads the window list, and stops reading it every frame once no menu bar is pulled down, no
    /// burst is running, and the pointer has left the menu bars or no full-screen app shows. A
    /// menu opened from a pulled-down menu bar keeps it down.
    private func poll() {
        readWindowList()
        if revealedDisplayIDs.isEmpty, burstEnd.timeIntervalSinceNow <= 0,
            fullScreenDisplayIDs.isEmpty || !Self.isPointerOnMenuBar
        {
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
        let pointer = NSEvent.mouseLocation
        let frame = screen.frame
        return (frame.minX..<frame.maxX).contains(pointer.x) && pointer.y >= frame.maxY - 1
    }

    /// Whether the pointer is on the menu bar of a screen, top edge included.
    private static var isPointerOnMenuBar: Bool {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.contains { screen in
            let menuBar = screen.menuBarFrame
            return (menuBar.minX..<menuBar.maxX).contains(pointer.x)
                && (menuBar.minY...menuBar.maxY).contains(pointer.y)
        }
    }
}
