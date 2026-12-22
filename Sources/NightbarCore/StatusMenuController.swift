import AppKit

/// The app's own icon in the menu bar, with its menu.
///
/// The icon can be hidden from its menu. Opening Nightbar again while it runs shows it again.
@MainActor
final class StatusMenuController: NSObject {
    private let settings: NightbarSettings
    private let updater: Updater
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    private lazy var toggleItem = makeItem("Nightbar", action: #selector(toggleBlackBar))
    private lazy var cornerRadiusItem = makeCornerRadiusItem()
    /// Nil where Nightbar cannot color the Dock (see `DockBackdrop.isAvailable`).
    private lazy var dockColoredItem =
        DockBackdrop.isAvailable
        ? makeItem("Color the Dock", action: #selector(toggleDockColored)) : nil
    private lazy var launchAtLoginItem = makeItem("Launch at Login", action: #selector(toggleLaunchAtLogin))
    private lazy var hideIconItem = makeItem("Hide Icon", action: #selector(hideIcon))
    private lazy var checkForUpdatesItem = makeItem("Check for Updates…", action: #selector(checkForUpdates))
    private lazy var colorsWindowController = ColorsWindowController(settings: settings)

    init(settings: NightbarSettings, updater: Updater) {
        self.settings = settings
        self.updater = updater
        super.init()
        statusItem.button?.image = MenuBarIcon.make()
        statusItem.menu = makeMenu()
        statusItem.isVisible = !settings.isIconHidden
    }

    func showIcon() {
        setIconHidden(false)
    }

    private func setIconHidden(_ isHidden: Bool) {
        settings.isIconHidden = isHidden
        statusItem.isVisible = !isHidden
    }

    // MARK: - Building the menu

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.addItem(toggleItem)
        menu.addItem(.separator())
        menu.addItem(cornerRadiusItem)
        menu.addItem(makeItem("Colors…", action: #selector(showColors)))
        if let dockColoredItem {
            menu.addItem(dockColoredItem)
        }
        menu.addItem(.separator())
        menu.addItem(launchAtLoginItem)
        menu.addItem(hideIconItem)
        menu.addItem(.separator())
        menu.addItem(checkForUpdatesItem)
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        return menu
    }

    private func makeItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func makeCornerRadiusItem() -> NSMenuItem {
        let submenu = NSMenu()
        for radius in CornerRadius.allCases {
            let item = makeItem(radius.title, action: #selector(chooseCornerRadius))
            item.representedObject = radius
            submenu.addItem(item)
        }
        let item = NSMenuItem(title: "Rounded Corners", action: nil, keyEquivalent: "")
        item.submenu = submenu
        return item
    }

    // MARK: - Menu actions

    @objc private func toggleBlackBar() {
        settings.isEnabled.toggle()
    }

    @objc private func toggleDockColored() {
        settings.isDockColored.toggle()
    }

    @objc private func chooseCornerRadius(_ sender: NSMenuItem) {
        guard let radius = sender.representedObject as? CornerRadius else { return }
        settings.cornerRadius = radius
    }

    @objc private func showColors() {
        colorsWindowController.show()
    }

    @objc private func hideIcon() {
        guard confirmHidingIcon() else { return }
        setIconHidden(true)
    }

    /// Tells the user how to get the icon back, unless they asked not to be told again.
    private func confirmHidingIcon() -> Bool {
        guard !settings.isHideIconAlertSuppressed else { return true }

        let alert = NSAlert()
        alert.messageText = "Hide the Nightbar icon?"
        alert.informativeText =
            "Nightbar keeps running. To show the icon again, open Nightbar from your Applications folder."
        alert.addButton(withTitle: "Hide Icon")
        alert.addButton(withTitle: "Cancel")
        alert.showsSuppressionButton = true

        NSApp.activate()
        let confirmed = alert.runModal() == .alertFirstButtonReturn
        if confirmed, alert.suppressionButton?.state == .on {
            settings.isHideIconAlertSuppressed = true
        }
        return confirmed
    }

    @objc private func checkForUpdates() {
        updater.checkForUpdates()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LaunchAtLogin.setEnabled(!LaunchAtLogin.isEnabled)
        } catch {
            NSApp.activate()
            NSAlert(error: error).runModal()
        }
    }
}

extension StatusMenuController: NSMenuDelegate {
    func menuWillOpen(_: NSMenu) {
        toggleItem.state = settings.isEnabled ? .on : .off
        dockColoredItem?.state = settings.isDockColored ? .on : .off
        launchAtLoginItem.state = LaunchAtLogin.isEnabled ? .on : .off
        for item in cornerRadiusItem.submenu?.items ?? [] {
            item.state = item.representedObject as? CornerRadius == settings.cornerRadius ? .on : .off
        }
    }
}

extension StatusMenuController: NSMenuItemValidation {
    /// Sparkle can't start a check while one runs, or when it could not start at all.
    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        item != checkForUpdatesItem || updater.canCheckForUpdates
    }
}
