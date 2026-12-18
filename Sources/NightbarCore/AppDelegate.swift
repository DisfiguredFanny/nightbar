import AppKit

/// Starts the menu bar overlay, Nightbar's own menu bar icon and the updater once the app has launched.
@MainActor
public final class AppDelegate: NSObject {
    private let settings: NightbarSettings
    private let overlay: MenuBarOverlay
    private var statusMenu: StatusMenuController?

    override public init() {
        let settings = NightbarSettings()
        self.settings = settings
        overlay = MenuBarOverlay(settings: settings)
        super.init()
    }
}

extension AppDelegate: NSApplicationDelegate {
    public func applicationDidFinishLaunching(_: Notification) {
        SiblingApps.quitOthers()
        statusMenu = StatusMenuController(overlay: overlay, settings: settings, updater: Updater())
        overlay.start()
    }

    /// Opening Nightbar while it already runs shows its icon again, in case it was hidden.
    public func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusMenu?.showIcon()
        return false
    }
}
