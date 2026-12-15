import AppKit

/// Starts the menu bar overlay, Nightbar's own menu bar icon and the updater once the app has launched.
@MainActor
public final class AppDelegate: NSObject {
    private let colorStore: MenuBarColorsStore
    private let overlay: MenuBarOverlay
    private var statusMenu: StatusMenuController?

    override public init() {
        let colorStore = MenuBarColorsStore()
        self.colorStore = colorStore
        overlay = MenuBarOverlay(colorStore: colorStore)
        super.init()
    }
}

extension AppDelegate: NSApplicationDelegate {
    public func applicationDidFinishLaunching(_: Notification) {
        SiblingApps.quitOthers()
        statusMenu = StatusMenuController(overlay: overlay, colorStore: colorStore, updater: Updater())
        overlay.start()
    }

    /// Opening Nightbar while it already runs shows its icon again, in case it was hidden.
    public func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusMenu?.showIcon()
        return false
    }
}
