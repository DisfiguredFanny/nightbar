import AppKit

/// A menu bar item of its own for `MenuBarAppearanceWatcher`: always in the menu bar, with no
/// width, so nothing shows.
///
/// macOS tells a status item how it draws the menu bar only while the item is in the menu bar; a
/// hidden item keeps the light appearance it started with. Inside Nightbar's icon, which the user
/// can hide, the watcher reported a light menu bar over a dark one after a restart, and the overlay
/// turned the whole menu bar black.
@MainActor
final class MenuBarAppearanceItem {
    /// Its own name, so macOS does not give it what it saved for another item, such as Nightbar's
    /// icon being hidden.
    static let autosaveName = "MenuBarAppearance"

    let statusItem: NSStatusItem
    private let watcher: MenuBarAppearanceWatcher

    /// Whether macOS draws the menu bar dark now.
    var isDark: Bool { watcher.isDark }

    /// `onChange` is called each time the menu bar switches between light and dark.
    init(statusBar: NSStatusBar = .system, onChange: @escaping (_ isDark: Bool) -> Void) {
        statusItem = statusBar.statusItem(withLength: 0)
        statusItem.autosaveName = Self.autosaveName
        // Setting the autosave name brings back a hidden flag macOS saved under it.
        statusItem.isVisible = true
        watcher = MenuBarAppearanceWatcher(onChange: onChange)
        statusItem.button?.addSubview(watcher)
    }
}
