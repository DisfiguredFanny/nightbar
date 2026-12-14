import CoreGraphics
import Foundation

/// A window the window server shows right now, with what Nightbar needs to know about it.
///
/// Read from the window list without window names, which macOS only gives with the Screen
/// Recording permission.
struct OnScreenWindow: Equatable {
    /// The owner the window server names for windows it draws itself, such as the menu bar.
    static let windowServerOwner = "Window Server"

    let layer: Int
    let ownerName: String?
    /// In display coordinates: from the top left of the main display, y downwards.
    let bounds: CGRect

    /// A window of an app at the normal window level.
    var isAppWindow: Bool {
        layer == Int(CGWindowLevelForKey(.normalWindow))
    }

    /// The window that shows the menu bar. macOS slides it up out of view to hide the menu bar.
    var isMenuBar: Bool {
        ownerName == Self.windowServerOwner && layer == Int(CGWindowLevelForKey(.mainMenuWindow))
    }

    /// Whether this is the menu bar of the display with the given bounds, wherever it slid to.
    func isMenuBar(of displayBounds: CGRect) -> Bool {
        isMenuBar && bounds.minX == displayBounds.minX && bounds.width == displayBounds.width
    }

    /// The windows on screen now, front to back. Desktop elements are left out.
    static func all() -> [Self] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.compactMap(Self.init)
    }

    init(layer: Int, ownerName: String?, bounds: CGRect) {
        self.layer = layer
        self.ownerName = ownerName
        self.bounds = bounds
    }

    /// Reads one entry of the window list. Nil when it has no layer or bounds.
    private init?(_ info: [String: Any]) {
        guard
            let layer = info[kCGWindowLayer as String] as? Int,
            let boundsInfo = info[kCGWindowBounds as String] as? NSDictionary,
            let bounds = CGRect(dictionaryRepresentation: boundsInfo as CFDictionary)
        else { return nil }
        self.init(layer: layer, ownerName: info[kCGWindowOwnerName as String] as? String, bounds: bounds)
    }
}
