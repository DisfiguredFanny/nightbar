import AppKit

/// A shape in the Dock's color right behind the Dock's glass, which blurs it into the Dock, so the
/// Dock takes that color (see `DockGeometry`). Drawn partly transparent, it lets some of the Dock's
/// own look show through (see `DockColors`).
///
/// It is one window at the level just below the Dock, so it sits above app windows, which the
/// Dock would blur otherwise. It sits in a Space of Nightbar's own above the desktops, so it stays
/// put while the user swipes between Spaces, as the Dock does (see
/// `WindowServer.keepInPlaceAcrossSpaces`). Without SkyLight it joins every Space instead, and
/// slides out and back in with each swipe. macOS hides the Dock where an app in full screen covers its display, on
/// a Space of its own or on a desktop, as VLC does, so the shape hides there, as `MenuBarOverlay`
/// learns from `MenuBarRevealWatcher`. It hides too while the active app asks macOS to hide the
/// Dock. A Dock that hides automatically slides in and out when Nightbar cannot tell, so the shape
/// then stays hidden; so it does over a full-screen app when the pointer brings the Dock up.
///
/// macOS posts no notification when the Dock changes size, but the app's copy of the Dock's place
/// changes on the main run loop (see `CoreDock`), so an observer reads it each time the run loop
/// goes idle, without a timer. The Dock reports a new size only once it has animated to it. While
/// it grows, the old shape stays inside the glass. When an app the Dock does not keep quits, the
/// Dock shrinks by its tile, so the shape pulls its ends in until the Dock reports its new size,
/// or for `pulledInTimeout` at most.
@MainActor
final class DockBackdrop {
    /// Just below the Dock, above app windows.
    static let level = NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) - 1)
    /// On every Space, should the window server not keep it in a Space of Nightbar's own.
    static let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    /// The longest the ends stay pulled in after an app quits, should the Dock keep its size.
    private static let pulledInTimeout: TimeInterval = 1.5

    private let coreDock: CoreDock
    private let window: NSWindow
    private var runLoopObserver: CFRunLoopObserver?
    private var terminationObserver: NSObjectProtocol?
    private var presentationObservation: NSKeyValueObservation?
    /// Runs while the ends are pulled in.
    private var pulledInTimer: Timer?
    /// The Dock's place when the observer last read it.
    private var placement: DockPlacement?
    /// The displays an app in full screen covers, where macOS hides the Dock.
    private var fullScreenDisplayIDs: Set<CGDirectDisplayID> = []

    /// Whether the shape follows the Dock.
    private var isStarted: Bool {
        runLoopObserver != nil
    }

    /// Whether the active app asks macOS to hide the Dock.
    private var activeAppHidesDock: Bool {
        !NSApp.currentSystemPresentationOptions.isDisjoint(with: [.hideDock, .autoHideDock])
    }

    /// Whether Nightbar can color the Dock: on the Liquid Glass Dock of macOS 26 and later, whose
    /// glass `DockGeometry` was measured on, when CoreDock loads.
    static var isAvailable: Bool {
        supportedCoreDock() != nil
    }

    /// A backdrop for the Dock, or nil where `isAvailable` is false.
    static func make(windowServer: any WindowServer) -> DockBackdrop? {
        supportedCoreDock().map { Self(coreDock: $0, windowServer: windowServer) }
    }

    private static func supportedCoreDock() -> CoreDock? {
        guard #available(macOS 26, *) else { return nil }
        return CoreDock.load()
    }

    private init(coreDock: CoreDock, windowServer: any WindowServer) {
        self.coreDock = coreDock
        window = ScreenOverlay.makeOverlayWindow(frame: .zero, level: Self.level)
        window.collectionBehavior = Self.behavior
        window.backgroundColor = .clear
        window.isOpaque = false
        let view = NSView()
        view.wantsLayer = true
        view.layer?.cornerCurve = .continuous
        window.contentView = view
        windowServer.keepInPlaceAcrossSpaces([window])
    }

    /// Draws the shape, and so the Dock, in `color`, with `opacity` from 0 to 1.
    func setColor(_ color: SRGBColor, opacity: Float) {
        window.contentView?.layer?.backgroundColor = color.nsColor.withAlphaComponent(CGFloat(opacity)).cgColor
    }

    /// Shows the shape behind the Dock and starts following the Dock.
    func start() {
        guard !isStarted else { return }
        observeRunLoop()
        observeApps()
        placement = coreDock.placement()
        update()
    }

    /// Hides the shape and stops following the Dock.
    func stop() {
        if let runLoopObserver {
            CFRunLoopObserverInvalidate(runLoopObserver)
        }
        runLoopObserver = nil
        if let terminationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(terminationObserver)
        }
        terminationObserver = nil
        presentationObservation = nil
        endPullIn()
        placement = nil
        window.orderOut(nil)
    }

    /// Places the shape again for the screens there are now.
    func screensDidChange() {
        update()
    }

    /// Hides the shape on the displays an app in full screen covers, and shows it on the others.
    func setFullScreenDisplayIDs(_ displayIDs: Set<CGDirectDisplayID>) {
        guard displayIDs != fullScreenDisplayIDs else { return }
        fullScreenDisplayIDs = displayIDs
        update()
    }

    /// Puts the shape just inside the Dock's glass and shows it, or hides it when it should not
    /// show.
    private func update() {
        guard let shape = neededShape() else {
            window.orderOut(nil)
            return
        }
        let shown = pulledInTimer == nil ? shape : shape.withEndsPulledIn()
        if window.frame != shown.frame {
            window.setFrame(shown.frame, display: false)
        }
        window.contentView?.layer?.cornerRadius = shown.cornerRadius
        if !window.isVisible {
            window.orderFrontRegardless()
        }
    }

    /// The shape behind the Dock, or nil when the Dock is hidden or cannot be followed, or Nightbar
    /// does not follow it.
    private func neededShape() -> DockBackdropShape? {
        let screens = NSScreen.screens
        guard
            isStarted, !activeAppHidesDock, let placement,
            let shape = DockGeometry.backdrop(
                for: placement, screenFrames: screens.map(\.frame),
                mainScreenHeight: screens.first?.frame.height ?? 0)
        else { return nil }

        let center = CGPoint(x: shape.frame.midX, y: shape.frame.midY)
        let displayID = screens.first { $0.frame.contains(center) }?.displayID
        guard let displayID, fullScreenDisplayIDs.contains(displayID) else { return shape }
        return nil
    }
}

// MARK: - Following the Dock

extension DockBackdrop {
    /// Reads the Dock's place each time the main run loop goes idle, which it does after the Dock
    /// updates it, and while menus track the pointer too.
    private func observeRunLoop() {
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.beforeWaiting.rawValue, true, 0) {
            [weak self] _, _ in
            // An observer of the main run loop runs on the main thread.
            MainActor.assumeIsolated { self?.readPlacement() }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        runLoopObserver = observer
    }

    /// Hears of apps that quit, and of the active app hiding or showing the Dock.
    private func observeApps() {
        terminationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.activationPolicy == .regular ? app?.bundleIdentifier : nil
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.appDidQuit(bundleID: bundleID) }
        }
        presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            // Key-value observing reports on the thread that made the change.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.update() } }
        }
    }

    /// A Dock that reports a new place has finished changing size, so the ends need not stay
    /// pulled in.
    private func readPlacement() {
        let current = coreDock.placement()
        guard current != placement else { return }
        placement = current
        endPullIn()
        update()
    }

    /// An app with a tile of its own quit. Unless the Dock keeps it, the Dock is about to shrink.
    private func appDidQuit(bundleID: String?) {
        guard let bundleID, !DockTiles.isKept(bundleID: bundleID) else { return }
        pulledInTimer?.invalidate()
        let timer = Timer(timeInterval: Self.pulledInTimeout, repeats: false) { [weak self] _ in
            // A timer on the main run loop fires on the main thread.
            MainActor.assumeIsolated {
                self?.endPullIn()
                self?.update()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        pulledInTimer = timer
        update()
    }

    private func endPullIn() {
        pulledInTimer?.invalidate()
        pulledInTimer = nil
    }
}
