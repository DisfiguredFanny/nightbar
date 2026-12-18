import CoreGraphics

/// The windows on screen at one moment, front to back (see `WindowList`).
struct WindowSnapshot {
    let windows: [OnScreenWindow]

    /// Whether an app covers the whole display, menu bar area included, as apps in full screen do:
    /// on a Space of their own, or in a full screen of their own on a desktop, as VLC does by
    /// default. Such an app has macOS hide the menu bar. Other app windows stop below the menu bar.
    func showsFullScreenApp(onDisplay displayBounds: CGRect) -> Bool {
        windows.contains { $0.isAppWindow && $0.bounds.contains(displayBounds) }
    }

    /// Whether part of the display's menu bar window is on the display, also while it slides
    /// down or up.
    func showsMenuBar(onDisplay displayBounds: CGRect) -> Bool {
        windows.contains { $0.isMenuBar(of: displayBounds) && $0.bounds.intersects(displayBounds) }
    }
}
