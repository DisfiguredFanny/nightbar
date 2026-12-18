import AppKit

/// Starts the menu bar overlay, Nightbar's own menu bar icon, the item that watches how macOS draws
/// the menu bar, and the updater once the app has launched.
@MainActor
public final class AppDelegate: NSObject {
    private let settings: NightbarSettings
    private let overlay: MenuBarOverlay
    private var statusMenu: StatusMenuController?
    private var appearanceItem: MenuBarAppearanceItem?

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
        statusMenu = StatusMenuController(settings: settings, updater: Updater())
        watchMenuBarAppearance()
        overlay.start()
    }

    /// Opening Nightbar while it already runs shows its icon again, in case it was hidden.
    public func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusMenu?.showIcon()
        return false
    }
}

extension AppDelegate {
    /// Keeps `NightbarSettings.menuBarAppearance` in step with how macOS draws the menu bar.
    private func watchMenuBarAppearance() {
        let item = MenuBarAppearanceItem { [weak settings] isDark in
            settings?.menuBarAppearance = MenuBarAppearance(isDark: isDark)
        }
        appearanceItem = item
        settings.menuBarAppearance = MenuBarAppearance(isDark: item.isDark)
    }
}
