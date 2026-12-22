import AppKit

/// A shape in the Dock's color right behind the Dock's glass, which blurs it into the Dock, so the
/// Dock takes that color (see `DockGeometry`). Drawn partly transparent, it lets some of the Dock's
/// own look show through (see `DockColors`).
///
/// It is a layer in one window at the level just below the Dock, so it sits above app windows,
/// which the Dock would blur otherwise. The window spans the screen's edge (see
/// `DockBackdropShape.track`), so the shape grows and shrinks inside it as the Dock does, moved by
/// Core Animation each frame, while the window keeps its size. It sits in a Space of Nightbar's
/// own above the desktops, so it stays put while the user swipes between Spaces, as the Dock does
/// (see `WindowServer.keepInPlaceAcrossSpaces`). Without SkyLight it joins every Space instead, and
/// slides out and back in with each swipe.
///
/// The glass blurs what lies just outside it into its edge, and draws a light highlight on its
/// rim, so the Dock's edges look like glass. Where the user wants them solid, the color spills out
/// past the glass by a point or two, and from a second window just above the Dock a shade in the
/// Dock's color covers the rim and fades inward over the band the glass shows lighter (see
/// `DockRimShade`), moving with the shape. macOS hides the Dock where an app in full screen covers
/// its display, on a Space of its own or on a desktop, as VLC does, so the shape hides there, as
/// `MenuBarOverlay` learns from `MenuBarRevealWatcher`. It hides too while the active app asks
/// macOS to hide the Dock. A Dock that hides automatically slides in and out when Nightbar cannot
/// tell, so the shape then stays hidden; so it does over a full-screen app when the pointer brings
/// the Dock up.
///
/// macOS posts no notification when the Dock changes size, but the app's copy of the Dock's place
/// changes on the main run loop (see `CoreDock`), so an observer reads it each time the run loop
/// goes idle, without a timer. The Dock reports a new size only once it has animated to it, and
/// for an app that launches only 0.4 seconds after that. So when an app launches or quits that has
/// a tile of its own, the shape's ends move with the glass at once, timed as the glass was
/// measured to move, until the Dock reports its new size, or for `predictionTimeout` at most (see
/// `DockTilePrediction`).
@MainActor
final class DockBackdrop {
    /// Just below the Dock, above app windows.
    static let level = NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) - 1)
    /// Just above the Dock, for the shade over its edge.
    static let rimLevel = NSWindow.Level(Int(CGWindowLevelForKey(.dockWindow)) + 1)
    /// On every Space, should the window server not keep it in a Space of Nightbar's own.
    static let behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    /// The longest the shape waits for the Dock to report the size it predicted, should the Dock
    /// keep its size.
    private static let predictionTimeout: TimeInterval = 1.5
    /// How long the ends take to move out for a tile the Dock gains. The glass is already moving
    /// when macOS posts that the app launches, and reaches its new size about 0.26 seconds later at
    /// a steady pace, so ends that move at a steady pace a little slower stay just inside it.
    private static let growDuration: CFTimeInterval = 0.27
    /// How long the ends take to pull in for a tile the Dock loses. The glass starts to move about
    /// 0.09 seconds after macOS posts that the app quit and takes 0.45 seconds at a steady pace, so
    /// ends that start at once and move at a steady pace a little faster stay just inside it, about
    /// 0.1 seconds ahead.
    private static let shrinkDuration: CFTimeInterval = 0.35

    private let coreDock: CoreDock
    private let window: NSWindow
    /// Holds the shade over the glass's edge.
    private let rimWindow: NSWindow
    private let layers = DockBackdropLayers()
    private var runLoopObserver: CFRunLoopObserver?
    private var appObservers: [NSObjectProtocol] = []
    private var presentationObservation: NSKeyValueObservation?
    /// Runs while the Dock is predicted to change size.
    private var predictionTimer: Timer?
    /// The Dock's place when the observer last read it.
    private var placement: DockPlacement?
    private var prediction = DockTilePrediction()
    /// The apps whose tile was predicted as they began to launch, so it is not predicted again
    /// once they have launched.
    private var launchingApps: Set<pid_t> = []
    /// The shape drawn now, or the one it is moving to. Nil while hidden.
    private var shownShape: DockBackdropShape?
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
        window.contentView = Self.makeLayerView(with: layers.shapeLayer)

        rimWindow = ScreenOverlay.makeOverlayWindow(frame: .zero, level: Self.rimLevel)
        rimWindow.collectionBehavior = Self.behavior
        rimWindow.backgroundColor = .clear
        rimWindow.isOpaque = false
        rimWindow.contentView = Self.makeLayerView(with: layers.rimLayer)
        windowServer.keepInPlaceAcrossSpaces([window, rimWindow])
    }

    private static func makeLayerView(with sublayer: CALayer) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        view.layer?.addSublayer(sublayer)
        return view
    }

    /// Draws the shape, and so the Dock, in `color`, with `opacity` from 0 to 1.
    func setColor(_ color: SRGBColor, opacity: Float) {
        layers.setColor(color, opacity: opacity)
        if let shownShape {
            layers.draw(for: shownShape)
        }
    }

    /// Makes the Dock's edges solid, or leaves them glass as macOS draws them.
    func setEdgeSolid(_ isSolid: Bool) {
        guard isSolid != layers.isEdgeSolid else { return }
        layers.setEdgeSolid(isSolid)
        if let shownShape {
            layers.draw(for: shownShape)
            layers.place(shownShape, animatedFor: nil)
        }
        update()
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
        for observer in appObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        appObservers = []
        presentationObservation = nil
        predictionTimer?.invalidate()
        predictionTimer = nil
        prediction.forget()
        launchingApps = []
        placement = nil
        hide()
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
}

// MARK: - Placing the shape

extension DockBackdrop {
    /// Puts the shape just inside the Dock's glass, as the Dock will be once it has gained or lost
    /// the tiles predicted, and shows it, or hides it when it should not show. With `animated`, the
    /// ends move there as the glass does; otherwise they are there at once.
    private func update(animated: Bool = false) {
        guard let reported = neededShape() else {
            hide()
            return
        }
        let shape = prediction.shape(from: reported)
        let track = shape.track
        layers.draw(for: shape)
        if window.frame != track {
            window.setFrame(track, display: false)
            rimWindow.setFrame(track, display: false)
            layers.place(shape, animatedFor: nil)
        } else if shape != shownShape {
            let duration = shownShape.map { $0.length < shape.length ? Self.growDuration : Self.shrinkDuration }
            layers.place(shape, animatedFor: animated ? duration : nil)
        }
        shownShape = shape
        if !window.isVisible {
            window.orderFrontRegardless()
        }
        if layers.isEdgeSolid {
            rimWindow.orderFrontRegardless()
        } else {
            rimWindow.orderOut(nil)
        }
    }

    private func hide() {
        window.orderOut(nil)
        rimWindow.orderOut(nil)
        shownShape = nil
    }

    /// The shape behind the Dock as it reports itself, or nil when the Dock is hidden or cannot be
    /// followed, or Nightbar does not follow it.
    private func neededShape() -> DockBackdropShape? {
        guard isStarted, !activeAppHidesDock, let placement, let shape = reportedShape(for: placement) else {
            return nil
        }
        let center = CGPoint(x: shape.frame.midX, y: shape.frame.midY)
        let displayID = NSScreen.screens.first { $0.frame.contains(center) }?.displayID
        guard let displayID, fullScreenDisplayIDs.contains(displayID) else { return shape }
        return nil
    }

    private func reportedShape(for placement: DockPlacement) -> DockBackdropShape? {
        let screens = NSScreen.screens
        return DockGeometry.backdrop(
            for: placement, screenFrames: screens.map(\.frame), mainScreenHeight: screens.first?.frame.height ?? 0)
    }
}

// MARK: - Following the Dock

extension DockBackdrop {
    /// What the Dock needs to know of an app that launches or quits.
    private struct AppEvent: Sendable {
        let processID: pid_t
        let bundleID: String?
        let isRegular: Bool

        init?(_ notification: Notification) {
            guard let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            else { return nil }
            processID = app.processIdentifier
            bundleID = app.bundleIdentifier
            isRegular = app.activationPolicy == .regular
        }
    }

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

    /// Hears of apps that launch and quit, and of the active app hiding or showing the Dock.
    private func observeApps() {
        appObservers = [
            observe(NSWorkspace.willLaunchApplicationNotification) { $0.appWillLaunch($1) },
            observe(NSWorkspace.didLaunchApplicationNotification) { $0.appDidLaunch($1) },
            observe(NSWorkspace.didTerminateApplicationNotification) { $0.appDidQuit($1) },
        ]
        presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            // Key-value observing reports on the thread that made the change.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.update() } }
        }
    }

    private func observe(
        _ name: Notification.Name, _ handle: @escaping @MainActor (DockBackdrop, AppEvent) -> Void
    ) -> NSObjectProtocol {
        NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) {
            [weak self] notification in
            guard let app = AppEvent(notification) else { return }
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated {
                guard let self else { return }
                handle(self, app)
            }
        }
    }

    /// The Dock reported a new place, so it has finished changing size: the tiles it gained or lost
    /// there are no longer pending.
    private func readPlacement() {
        let current = coreDock.placement()
        guard current != placement else { return }
        prediction.dockDidReport(from: placement.flatMap(reportedShape(for:)), to: reportedShape(for: current))
        placement = current
        if !prediction.isPending {
            predictionTimer?.invalidate()
            predictionTimer = nil
        }
        update()
    }

    private func appWillLaunch(_ app: AppEvent) {
        launchingApps.insert(app.processID)
        tileWillAppear(for: app)
    }

    /// An app launched without saying it would, as an app started from the command line does.
    private func appDidLaunch(_ app: AppEvent) {
        guard launchingApps.remove(app.processID) == nil else { return }
        tileWillAppear(for: app)
    }

    /// The Dock grows by the app's tile at once, unless it shows recent apps, where the app may
    /// only move from the recent to the running ones.
    private func tileWillAppear(for app: AppEvent) {
        guard isStarted, !DockTiles.showsRecents, hasTileOfItsOwn(app) else { return }
        prediction.tileWillAppear()
        waitForDock()
        update(animated: true)
    }

    /// The Dock shrinks by the app's tile at once. Where it shows recent apps, the app may only
    /// move to them, but the shape pulls in anyway, as it then stays inside the glass.
    private func appDidQuit(_ app: AppEvent) {
        launchingApps.remove(app.processID)
        guard isStarted, hasTileOfItsOwn(app) else { return }
        prediction.tileWillLeave()
        waitForDock()
        update(animated: true)
    }

    /// Whether the Dock gives the app a tile of its own while it runs: an app with a regular
    /// window, not kept in the Dock, with no other copy running.
    private func hasTileOfItsOwn(_ app: AppEvent) -> Bool {
        guard app.isRegular, let bundleID = app.bundleID, !DockTiles.isKept(bundleID: bundleID) else { return false }
        return !NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == bundleID && $0.processIdentifier != app.processID
        }
    }

    private func waitForDock() {
        predictionTimer?.invalidate()
        let timer = Timer(timeInterval: Self.predictionTimeout, repeats: false) { [weak self] _ in
            // A timer on the main run loop fires on the main thread.
            MainActor.assumeIsolated { self?.dockKeptItsSize() }
        }
        RunLoop.main.add(timer, forMode: .common)
        predictionTimer = timer
    }

    /// The Dock did not change size as predicted. Ends pulled in move back out as the glass would;
    /// ends that moved out past the glass go back at once.
    private func dockKeptItsSize() {
        let wasPulledIn = prediction.pendingTiles < 0
        predictionTimer = nil
        prediction.forget()
        update(animated: wasPulledIn)
    }
}
