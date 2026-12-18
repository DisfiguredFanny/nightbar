import CoreGraphics
import Foundation

/// Reads the window server's list of windows, with public API.
///
/// The list leaves out window names, which macOS only gives with the Screen Recording permission,
/// so reading it needs no permission.
enum WindowList {
    /// The windows on screen now, front to back. Desktop elements are left out.
    static func onScreenWindows() -> WindowSnapshot {
        let entries = entries(options: [.optionOnScreenOnly, .excludeDesktopElements])
        return WindowSnapshot(windows: entries.compactMap(OnScreenWindow.init))
    }

    /// The IDs of the menu bar windows there are now. macOS slides a hidden menu bar out of view,
    /// so this reads every window, shown or not.
    static func menuBarWindowIDs() -> Set<CGWindowID> {
        menuBarWindowIDs(in: entries(options: .optionAll))
    }

    /// The IDs of the menu bar windows among the entries of a window list, shown or not.
    static func menuBarWindowIDs(in entries: [[String: Any]]) -> Set<CGWindowID> {
        Set(
            entries.compactMap { info in
                guard OnScreenWindow(info)?.isMenuBar == true else { return nil }
                return (info[kCGWindowNumber as String] as? NSNumber)?.uint32Value
            })
    }

    private static func entries(options: CGWindowListOption) -> [[String: Any]] {
        CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
    }
}
