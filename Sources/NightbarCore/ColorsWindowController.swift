import AppKit
import SwiftUI

/// The window to choose Nightbar's colors in. It opens in the middle of the screen the pointer is
/// on, and stays put while it is open.
@MainActor
final class ColorsWindowController: NSObject {
    private let model: MenuBarColorsModel
    private lazy var window = makeWindow()

    init(settings: NightbarSettings) {
        model = MenuBarColorsModel(settings: settings)
        super.init()
    }

    func show() {
        NSApp.activate()
        let isOpening = !window.isVisible
        if isOpening {
            center(window)
        }
        window.makeKeyAndOrderFront(nil)
        // macOS may refuse to activate Nightbar, and then puts the window behind the active app's.
        window.orderFrontRegardless()
        if isOpening {
            // With keyboard navigation on, macOS focuses the first color circle as the window opens.
            // Nothing starts focused; Tab still reaches every control.
            window.makeFirstResponder(nil)
        }
    }

    /// Puts the window in the middle of the screen the pointer is on, where the user just chose
    /// Colors… from the menu, below the menu bar and beside the Dock. `NSWindow.center()` puts a
    /// window higher than the middle.
    ///
    /// SwiftUI sizes the window only as it shows, and a window that grows keeps its bottom left
    /// corner, so the window takes the size of its content first.
    private func center(_ window: NSWindow) {
        if let content = window.contentViewController?.view {
            window.setContentSize(content.fittingSize)
        }
        let pointer = NSEvent.mouseLocation
        // Unlike `CGRect.contains`, `NSMouseInRect` counts the top edge of the screen as part of it.
        let pointerScreen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) }
        guard let screen = pointerScreen ?? NSScreen.main else { return }
        window.setFrameOrigin(Self.centeredOrigin(of: window.frame.size, in: screen.visibleFrame))
    }

    /// The origin that puts a window of `size` in the middle of `area`, on whole points.
    static func centeredOrigin(of size: CGSize, in area: CGRect) -> CGPoint {
        CGPoint(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded())
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ColorsView(model: model)))
        window.title = "Menu Bar Colors"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }
}

extension ColorsWindowController: NSWindowDelegate {
    /// The window and its color circles stay around, so the shared Colors panel would keep
    /// changing the menu bar. It closes with the window and lets go of its circle.
    func windowWillClose(_: Notification) {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.orderOut(nil)
    }
}
