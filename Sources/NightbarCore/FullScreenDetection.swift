import CoreGraphics

/// Tells whether an app covers a whole screen, menu bar area included, from the windows on screen.
///
/// Apps in full screen do: on a Space of their own, or in a full screen of their own on a desktop,
/// as VLC does by default. Such an app has macOS hide the menu bar.
enum FullScreenDetection {
    /// An app in full screen has a window that covers the whole display, menu bar area
    /// included. Other app windows stop below the menu bar.
    static func showsFullScreenWindow(displayBounds: CGRect, appWindowBounds: [CGRect]) -> Bool {
        appWindowBounds.contains { $0.contains(displayBounds) }
    }

    /// Looks at the windows on screen right now. An unknown display counts as not full screen.
    static func showsFullScreenWindow(on displayID: CGDirectDisplayID?) -> Bool {
        guard let displayID else { return false }
        return showsFullScreenWindow(displayBounds: CGDisplayBounds(displayID), windows: OnScreenWindow.all())
    }

    /// Whether one of the app windows among `windows` covers the whole display.
    static func showsFullScreenWindow(displayBounds: CGRect, windows: [OnScreenWindow]) -> Bool {
        showsFullScreenWindow(
            displayBounds: displayBounds, appWindowBounds: windows.filter(\.isAppWindow).map(\.bounds))
    }
}
