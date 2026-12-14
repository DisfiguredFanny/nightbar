import CoreGraphics
import Foundation

extension Notification.Name {
    /// Posted on the main queue when the window server moves, shows or hides a menu bar window.
    static let menuBarWindowDidChange = Notification.Name("NightbarMenuBarWindowDidChange")
}

/// Tells when the window server moves, shows or hides the menu bar, so Nightbar can follow the
/// menu bar sliding over a full-screen app without reading the window list every frame.
///
/// macOS has no public notification for this. SkyLight reports these events for the windows a
/// connection asks about: one event per frame while the menu bar slides, a few milliseconds before
/// the window list shows the move. Without SkyLight, `isAvailable` is false.
@MainActor
enum MenuBarWindowEvents {
    private static let skyLight = SkyLight.load()
    private static var isRegistered = false
    private static var watchedWindowIDs: Set<CGWindowID> = []

    /// Whether the window server can report on the menu bar windows.
    static var isAvailable: Bool {
        skyLight?.requestNotificationsForWindows != nil
    }

    /// Starts posting `menuBarWindowDidChange` for the menu bar windows there are now. The window
    /// server gives the menu bar a new window now and then, so call it again whenever that may
    /// have happened, such as on a Space change. It reads the window list only when called.
    static func watch() {
        guard let skyLight, let requestNotifications = skyLight.requestNotificationsForWindows else { return }
        if !isRegistered {
            for event in [SkyLight.windowMovedEvent, SkyLight.windowShownEvent, SkyLight.windowHiddenEvent] {
                _ = skyLight.registerNotifyProc(skyLight.connection, postMenuBarWindowDidChange, event, nil)
            }
            isRegistered = true
        }
        let windowList = CGWindowListCopyWindowInfo(.optionAll, kCGNullWindowID) as? [[String: Any]] ?? []
        let windowIDs = menuBarWindowIDs(in: windowList)
        guard windowIDs != watchedWindowIDs else { return }
        watchedWindowIDs = windowIDs
        let sortedIDs = windowIDs.sorted()
        _ = requestNotifications(skyLight.connection, sortedIDs, Int32(sortedIDs.count))
    }

    /// The IDs of the menu bar windows among the entries of a window list, shown or not.
    static func menuBarWindowIDs(in windowList: [[String: Any]]) -> Set<CGWindowID> {
        Set(
            windowList.compactMap { info in
                guard OnScreenWindow(info)?.isMenuBar == true else { return nil }
                return (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value
            })
    }
}

/// Called by the window server for the events `MenuBarWindowEvents` registers.
private let postMenuBarWindowDidChange: SkyLight.NotifyProc = { _, _, _, _, _ in
    DispatchQueue.main.async {
        NotificationCenter.default.post(name: .menuBarWindowDidChange, object: nil)
    }
}
