import AppKit

/// The window server through SkyLight, the private framework behind it, which Mission Control uses
/// itself: it lists the Spaces of each display, puts windows on Spaces that are not active, and
/// reports when the user adds or removes a Space and each time a menu bar window moves.
///
/// SkyLight reports on the windows a connection asks about, and the window server gives the menu
/// bar a new window now and then. So while an action observes the menu bar, this asks again for
/// the menu bar windows there are whenever that may have happened: when the active Space changes,
/// and when an app hides or shows the menu bar. It reads the window list for that only then.
@MainActor
final class SkyLightWindowServer {
    private let skyLight: SkyLight
    private let spacesChange = Observers()
    private let menuBarWindowMove = Observers()
    /// The events SkyLight calls `relayEvent` for. Nightbar never takes them back.
    private var registeredEvents: Set<UInt32> = []
    /// The menu bar windows SkyLight reports on.
    private var watchedMenuBarWindowIDs: Set<CGWindowID> = []
    private var spaceObserver: NSObjectProtocol?
    private var presentationObservation: NSKeyValueObservation?
    /// Nightbar's own Space above the desktops (see `keepInPlaceAcrossSpaces`), made the first
    /// time a window needs it.
    private var ownSpaceID: SpaceID?

    init(skyLight: SkyLight) {
        self.skyLight = skyLight
        EventRelay.handle = { [weak self] event in self?.handle(event) }
    }

    /// The actions observing one event, called in the order they started observing.
    @MainActor
    private final class Observers {
        private var actions: [(number: Int, action: @MainActor () -> Void)] = []
        private var nextNumber = 0

        var isEmpty: Bool { actions.isEmpty }

        func add(_ action: @escaping @MainActor () -> Void) -> WindowServerObservation {
            let number = nextNumber
            nextNumber += 1
            actions.append((number, action))
            return WindowServerObservation { [weak self] in self?.actions.removeAll { $0.number == number } }
        }

        func callAll() {
            for (_, action) in actions {
                action()
            }
        }
    }

    private func handle(_ event: UInt32) {
        switch event {
        case SkyLight.spaceCreatedEvent, SkyLight.spaceDestroyedEvent:
            spacesChange.callAll()
        case SkyLight.windowMovedEvent, SkyLight.windowShownEvent, SkyLight.windowHiddenEvent:
            menuBarWindowMove.callAll()
        default:
            break
        }
    }

    /// Has SkyLight call `relayEvent` for these events, each only once.
    private func register(_ events: [UInt32]) {
        for event in events where !registeredEvents.contains(event) {
            _ = skyLight.registerNotifyProc(skyLight.connection, relayEvent, event, nil)
            registeredEvents.insert(event)
        }
    }

    /// The window server names displays by UUID in its list of Spaces.
    private static func uuidString(of displayID: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String?
    }
}

// MARK: - Menu bar windows

extension SkyLightWindowServer {
    /// Has SkyLight report on the menu bar windows there are now, if they changed.
    private func watchMenuBarWindows() {
        guard let requestNotifications = skyLight.requestNotificationsForWindows else { return }
        let windowIDs = WindowList.menuBarWindowIDs()
        guard windowIDs != watchedMenuBarWindowIDs else { return }
        watchedMenuBarWindowIDs = windowIDs
        let sortedIDs = windowIDs.sorted()
        _ = requestNotifications(skyLight.connection, sortedIDs, Int32(sortedIDs.count))
    }

    /// Watches the menu bar windows again whenever the menu bar may have a new window.
    private func followNewMenuBarWindows() {
        guard spaceObserver == nil else { return }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.watchMenuBarWindows() }
        }
        presentationObservation = NSApplication.shared.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            // Key-value observing reports on the thread that made the change.
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.watchMenuBarWindows() } }
        }
    }

    /// Stops `followNewMenuBarWindows` once no action observes the menu bar.
    private func stopFollowingNewMenuBarWindowsIfUnobserved() {
        guard menuBarWindowMove.isEmpty else { return }
        if let spaceObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver)
        }
        spaceObserver = nil
        presentationObservation = nil
    }
}

// MARK: - Own Space

extension SkyLightWindowServer {
    /// Makes Nightbar's own Space and shows it, at the level of the desktops, so its windows keep
    /// their window levels among the windows of the desktop shown: above app windows, below the
    /// Dock. The window server shows the Space on every display for as long as Nightbar runs. Nil
    /// when the window server makes none.
    private func makeOwnSpace(with ownSpace: SkyLight.OwnSpace) -> SpaceID? {
        if let ownSpaceID { return ownSpaceID }
        let space = ownSpace.create(skyLight.connection, SkyLight.userSpaceType, nil)
        guard space != 0 else { return nil }
        _ = ownSpace.setAbsoluteLevel(skyLight.connection, space, 0)
        _ = ownSpace.show(skyLight.connection, [space] as CFArray)
        ownSpaceID = space
        return space
    }
}

// MARK: - WindowServer

extension SkyLightWindowServer: WindowServer {
    var reportsMenuBarWindowMoves: Bool {
        skyLight.requestNotificationsForWindows != nil
    }

    func spaces(ofDisplays displayIDs: [CGDirectDisplayID]) -> [CGDirectDisplayID: DisplaySpaces]? {
        guard let list = skyLight.copyManagedDisplaySpaces(skyLight.connection) else { return nil }
        let displaySpaces = DisplaySpaces.parse(list.takeRetainedValue() as? [[String: Any]] ?? [])
        return displayIDs.reduce(into: [:]) { spaces, displayID in
            spaces[displayID] = DisplaySpaces.spaces(ofDisplay: Self.uuidString(of: displayID), in: displaySpaces)
        }
    }

    func spaceIDs(of window: NSWindow) -> [SpaceID] {
        let spaces = skyLight.copySpacesForWindows(
            skyLight.connection, SkyLight.allSpacesMask, [window.windowNumber] as CFArray)
        return (spaces?.takeRetainedValue() as? [NSNumber] ?? []).map(\.uint64Value)
    }

    func move(_ windows: [NSWindow], to space: SpaceID) {
        let windowNumbers = windows.map(\.windowNumber) as CFArray
        skyLight.addWindowsToSpaces(skyLight.connection, windowNumbers, [space] as CFArray)
    }

    func keepInPlaceAcrossSpaces(_ windows: [NSWindow]) {
        guard let ownSpace = skyLight.ownSpace, let space = makeOwnSpace(with: ownSpace) else { return }
        let windowNumbers = windows.map(\.windowNumber) as CFArray
        _ = ownSpace.addWindowsAndRemoveFromSpaces(skyLight.connection, space, windowNumbers, SkyLight.allSpacesMask)
    }

    func onScreenWindows() -> WindowSnapshot {
        WindowList.onScreenWindows()
    }

    func onSpacesChange(_ action: @escaping @MainActor () -> Void) -> WindowServerObservation {
        register([SkyLight.spaceCreatedEvent, SkyLight.spaceDestroyedEvent])
        return spacesChange.add(action)
    }

    func onMenuBarWindowMove(_ action: @escaping @MainActor () -> Void) -> WindowServerObservation {
        let observation = menuBarWindowMove.add(action)
        guard reportsMenuBarWindowMoves else { return observation }
        register([SkyLight.windowMovedEvent, SkyLight.windowShownEvent, SkyLight.windowHiddenEvent])
        watchMenuBarWindows()
        followNewMenuBarWindows()
        return WindowServerObservation { [weak self] in
            observation.cancel()
            self?.stopFollowingNewMenuBarWindowsIfUnobserved()
        }
    }
}

// MARK: - Events

/// Takes the events SkyLight reports to the `SkyLightWindowServer`. SkyLight calls a C function,
/// which cannot hold a reference to it, so the events go through this one static hop.
@MainActor
private enum EventRelay {
    static var handle: (@MainActor (UInt32) -> Void)?
}

/// Called by the window server for the events `SkyLightWindowServer` registers. Hands them on on
/// the main queue, after the window server has updated its lists.
private let relayEvent: SkyLight.NotifyProc = { event, _, _, _, _ in
    DispatchQueue.main.async {
        MainActor.assumeIsolated { EventRelay.handle?(event) }
    }
}
