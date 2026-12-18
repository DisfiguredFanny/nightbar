import CoreGraphics
import Testing

@testable import NightbarCore

@MainActor
struct MenuBarWindowEventsTests {
    private func entry(windowID: Int, layer: CGWindowLevelKey, owner: String) -> [String: Any] {
        [
            kCGWindowNumber as String: windowID,
            kCGWindowLayer as String: Int(CGWindowLevelForKey(layer)),
            kCGWindowOwnerName as String: owner,
            kCGWindowBounds as String: CGRect(x: 0, y: 0, width: 1728, height: 33).dictionaryRepresentation,
        ]
    }

    /// Entries as the window list gave them: the menu bar, and other apps' windows at its level.
    @Test func findsTheMenuBarWindowsOnly() {
        let windowList = [
            entry(windowID: 20076, layer: .mainMenuWindow, owner: OnScreenWindow.windowServerOwner),
            entry(windowID: 20079, layer: .mainMenuWindow, owner: OnScreenWindow.windowServerOwner),
            entry(windowID: 312, layer: .mainMenuWindow, owner: "MenuBarAgent"),
            entry(windowID: 20165, layer: .normalWindow, owner: "VLC"),
        ]

        #expect(MenuBarWindowEvents.menuBarWindowIDs(in: windowList) == [20076, 20079])
    }
}
