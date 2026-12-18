import AppKit
import Testing

@testable import NightbarCore

/// macOS tells a status item how it draws the menu bar only while the item is in the menu bar, so
/// the item that watches it must stay there and take no room. These tests use a status bar of their
/// own, so nothing shows in the menu bar.
@MainActor
struct MenuBarAppearanceItemTests {
    @Test func staysInTheMenuBarWithNoWidth() {
        let item = MenuBarAppearanceItem(statusBar: NSStatusBar()) { _ in }

        #expect(item.statusItem.isVisible)
        #expect(item.statusItem.length == 0)
    }

    /// macOS saves whether a status item is hidden under its autosave name, as it did for
    /// Nightbar's icon when the user hid it.
    @Test func staysInTheMenuBarWhenMacOSSavedItHidden() {
        let key = "NSStatusItem VisibleCC \(MenuBarAppearanceItem.autosaveName)"
        UserDefaults.standard.set(false, forKey: key)
        defer { UserDefaults.standard.removeObject(forKey: key) }

        let item = MenuBarAppearanceItem(statusBar: NSStatusBar()) { _ in }

        #expect(item.statusItem.isVisible)
    }

    @Test func readsHowMacOSDrawsTheMenuBarNow() {
        let item = MenuBarAppearanceItem(statusBar: NSStatusBar()) { _ in }

        item.statusItem.button?.appearance = NSAppearance(named: .vibrantDark)
        #expect(item.isDark)

        item.statusItem.button?.appearance = NSAppearance(named: .vibrantLight)
        #expect(!item.isDark)
    }

    @Test func reportsEachSwitchBetweenLightAndDark() {
        var reports: [Bool] = []
        let item = MenuBarAppearanceItem(statusBar: NSStatusBar()) { reports.append($0) }

        item.statusItem.button?.appearance = NSAppearance(named: .vibrantDark)
        item.statusItem.button?.appearance = NSAppearance(named: .vibrantLight)

        #expect(reports.suffix(2) == [true, false])
    }
}
