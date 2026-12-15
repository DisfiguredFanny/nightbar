import AppKit
import SwiftUI

/// The window to choose the menu bar colours in. It stays around once made, so it opens again
/// where the user left it.
@MainActor
final class ColoursWindowController {
    private let model: MenuBarColoursModel
    private lazy var window = makeWindow()

    init(overlay: MenuBarOverlay, colourStore: MenuBarColoursStore) {
        model = MenuBarColoursModel(overlay: overlay, colourStore: colourStore)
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
        window.center()
        return window
    }
}
