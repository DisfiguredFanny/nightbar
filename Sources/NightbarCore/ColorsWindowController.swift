import AppKit
import SwiftUI

/// The window to choose the menu bar colors in. It stays around once made, so it opens again
/// where the user left it.
@MainActor
final class ColorsWindowController: NSObject {
    private let model: MenuBarColorsModel
    private lazy var window = makeWindow()

    init(overlay: MenuBarOverlay, colorStore: MenuBarColorsStore) {
        model = MenuBarColorsModel(overlay: overlay, colorStore: colorStore)
        super.init()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ColorsView(model: model)))
        window.title = "Menu Bar Colors"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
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
