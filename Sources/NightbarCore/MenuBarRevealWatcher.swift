import AppKit

/// Reports on which displays an app in full screen covers the screen, and on which the menu bar
/// is pulled down over it.
///
/// It is the link between AppKit and `MenuBarRevealState`, which decides all that: it watches the
/// pointer, the presentation options of the active app, the Space and the menu bar windows, and
/// hands each change to the state with what the screens show at that moment. While the state asks
/// for it, it hands the state a tick every frame.
///
/// macOS posts no notification when the menu bar slides down over a full-screen app, but the
/// window server reports each frame the menu bar window moves (see `WindowServer`). An app that
/// goes full screen on a desktop, as VLC does by default, changes no Space. It has macOS hide the
/// menu bar, though, and macOS then changes `currentSystemPresentationOptions` in every app, which
/// key-value observing reports, also when the app goes full screen from the keyboard.
@MainActor
final class MenuBarRevealWatcher {
    /// One frame at 60 Hz, so the menu bar is black from the first frames of its slide.
    private static let pollInterval: TimeInterval = 1.0 / 60

    private let windowServer: any WindowServer
    private let onChange: () -> Void
    private var pointerMonitor: Any?
    private var pollTimer: Timer?
    private var presentationObservation: NSKeyValueObservation?
    private var spaceObserver: NSObjectProtocol?
    private var menuBarWindowObservation: WindowServerObservation?
    private var state = MenuBarRevealState()

    /// `onChange` is called each time `revealedDisplayIDs`, `coveredDisplayIDs` or
    /// `fullScreenDisplayIDs` change.
    init(windowServer: any WindowServer = WindowServerFactory.system, onChange: @escaping () -> Void) {
        self.windowServer = windowServer
        self.onChange = onChange
    }

    /// Starts following the pointer and the full-screen apps. Watching the pointer and the
    /// presentation options of other apps needs no permission.
    func start() {
        guard pointerMonitor == nil else { return }
        // First, so on a Space change the window server watches the menu bar's windows again
        // before the watcher reads the window list.
        menuBarWindowObservation = windowServer.onMenuBarWindowMove { [weak self] in self?.handle(.menuBarWindowMoved) }
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            // AppKit calls global event monitors on the main thread.
            MainActor.assumeIsolated { self?.handle(.pointerMoved) }
        }
        presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            // Key-value observing reports on the thread that made the change.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.handle(.presentationOptionsChanged) } }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.handle(.activeSpaceChanged) }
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
        menuBarWindowObservation?.cancel()
        menuBarWindowObservation = nil
        state.reset()
        updatePollTimer()
    }

    /// Reads the window list into `revealedDisplayIDs`, `coveredDisplayIDs` and
    /// `fullScreenDisplayIDs`, and calls `onChange` when any of them changed. Call it to be sure they match the windows on screen now.
    func readWindowList() {
        handle(.readingRequested)
    }

    /// The displays an app in full screen covers, where macOS hides the Dock.
    var fullScreenDisplayIDs: Set<CGDirectDisplayID> {
        state.fullScreenDisplayIDs
    }

    /// Hands an event to the state with what the screens show now, calls `onChange` when the
    /// state's sets changed, and reads the window list every frame as long as the state says.
    private func handle(_ event: MenuBarRevealState.Event) {
        let snapshot = MenuBarRevealState.Snapshot(
            now: Date(), displays: NSScreen.screens.compactMap(MenuBarRevealState.Display.init(screen:)),
            pointerLocation: NSEvent.mouseLocation, windows: self.windowServer.onScreenWindows(),
            reportsMenuBarWindowMoves: windowServer.reportsMenuBarWindowMoves)
        if state.handle(event, snapshot) {
            onChange()
        }
        updatePollTimer()
    }

    /// Starts or stops the poll timer to match `keepsReadingEveryFrame`.
    private func updatePollTimer() {
        if state.keepsReadingEveryFrame, pollTimer == nil {
            pollTimer = Self.startTimer(interval: Self.pollInterval) { [weak self] in self?.handle(.pollTick) }
        } else if !state.keepsReadingEveryFrame {
            pollTimer?.invalidate()
            pollTimer = nil
        }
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
}

extension MenuBarRevealState.Display {
    /// The display a screen shows, or nil when macOS does not report its ID.
    @MainActor
    init?(screen: NSScreen) {
        guard let displayID = screen.displayID else { return nil }
        self.init(
            displayID: displayID, bounds: CGDisplayBounds(displayID), frame: screen.frame,
            menuBarFrame: screen.menuBarFrame,
            reservesSpaceForMenuBar: screen.reservesSpaceForMenuBar)
    }
}

// MARK: - FullScreenAppWatching

extension MenuBarRevealWatcher: FullScreenAppWatching {
    /// The displays whose menu bar is pulled down over a full-screen app.
    var revealedDisplayIDs: Set<CGDirectDisplayID> {
        state.revealedDisplayIDs
    }

    /// The displays where an app in full screen covers a menu bar that otherwise takes space. A
    /// menu bar that hides automatically lets other windows reach the top too.
    var coveredDisplayIDs: Set<CGDirectDisplayID> {
        state.coveredDisplayIDs
    }
}
