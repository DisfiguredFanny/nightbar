import AppKit
import SwiftUI

/// The window to choose the menu bar colours in. It stays around once made, so it opens again
/// where the user left it.
@MainActor
final class ColoursWindowController: NSObject {
    private let model: MenuBarColoursModel
    private lazy var window = makeWindow()

    init(overlay: MenuBarOverlay, colourStore: MenuBarColoursStore) {
        model = MenuBarColoursModel(overlay: overlay, colourStore: colourStore)
        super.init()
    }

    func show() {
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: ColoursView(model: model)))
        window.title = "Menu Bar Colours"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}

extension ColoursWindowController: NSWindowDelegate {
    /// The window and its colour circles stay around, so the shared Colors panel would keep
    /// changing the menu bar. It closes with the window and lets go of its circle.
    func windowWillClose(_: Notification) {
        let panel = NSColorPanel.shared
        panel.setTarget(nil)
        panel.setAction(nil)
        panel.orderOut(nil)
    }
}
