import AppKit

/// Reports on which displays the menu bar is pulled down over a full-screen app.
///
/// A full-screen app has macOS hide the menu bar. When the pointer reaches the top of the screen,
/// macOS slides the menu bar down over the app, with a slice of the wallpaper painted behind it,
/// so it no longer shows Nightbar's black strip. macOS posts no notification for this, so the
/// watcher reads the window list. It only does so while the pointer is on a menu bar or a menu bar
/// is pulled down, as that is when the menu bar can slide down or up. A read takes about half a
/// millisecond.
@MainActor
final class MenuBarRevealWatcher {
    /// One frame at 60 Hz, so the menu bar is black from the first frames of its slide.
    private static let pollInterval: TimeInterval = 1.0 / 60

    private let onChange: (_ displayIDs: Set<CGDirectDisplayID>) -> Void
    private var pointerMonitor: Any?
    private var pollTimer: Timer?

    /// The displays whose menu bar is pulled down over a full-screen app.
    private(set) var revealedDisplayIDs: Set<CGDirectDisplayID> = []

    /// `onChange` is called with the displays whose menu bar is pulled down, each time they change.
    init(onChange: @escaping (_ displayIDs: Set<CGDirectDisplayID>) -> Void) {
        self.onChange = onChange
    }

    /// Starts following the pointer. Watching the pointer of other apps needs no permission.
    func start() {
        guard pointerMonitor == nil else { return }
        pointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            // AppKit calls global event monitors on the main thread.
            MainActor.assumeIsolated { self?.pointerDidMove() }
        }
    }

    /// Whether the menu bar of a display is pulled down over a full-screen app: part of the menu bar
    /// window is on the display, also while it slides down or up, and an app window covers the
    /// whole display.
    static func isMenuBarRevealed(displayBounds: CGRect, windows: [OnScreenWindow]) -> Bool {
        let isMenuBarOnDisplay = windows.contains {
            $0.isMenuBar && $0.bounds.minX == displayBounds.minX && $0.bounds.width == displayBounds.width
                && $0.bounds.intersects(displayBounds)
        }
        return isMenuBarOnDisplay
            && FullScreenDetection.showsFullScreenWindow(displayBounds: displayBounds, windows: windows)
    }

    private func pointerDidMove() {
        guard pollTimer == nil, Self.isPointerOnMenuBar else { return }
        pollTimer = Timer.scheduledTimer(withTimeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            // A timer scheduled on the main run loop fires on the main thread.
            MainActor.assumeIsolated { self?.poll() }
        }
        poll()
    }

    /// Reads the window list, and stops reading it once no menu bar is pulled down and the pointer
    /// has left the menu bars. A menu opened from a pulled-down menu bar keeps it down.
    private func poll() {
        let windows = OnScreenWindow.all()
        let revealed = Set(
            NSScreen.screens.compactMap(\.displayID).filter {
                Self.isMenuBarRevealed(displayBounds: CGDisplayBounds($0), windows: windows)
            })
        if revealed != revealedDisplayIDs {
            revealedDisplayIDs = revealed
            onChange(revealed)
        }
        if revealed.isEmpty, !Self.isPointerOnMenuBar {
            pollTimer?.invalidate()
            pollTimer = nil
        }
    }

    /// Whether the pointer is on the menu bar of a screen, top edge included, where it pulls down
    /// a hidden menu bar.
    private static var isPointerOnMenuBar: Bool {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.contains { screen in
            let menuBar = screen.menuBarFrame
            return (menuBar.minX..<menuBar.maxX).contains(pointer.x)
                && (menuBar.minY...menuBar.maxY).contains(pointer.y)
        }
    }
}
