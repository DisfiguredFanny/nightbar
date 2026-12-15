import AppKit
import SwiftUI

/// A colour drawn as a circle, like the colour choices in System Settings. Clicking it opens the
/// colours panel to change it.
struct ColourCircle: View {
    let title: LocalizedStringKey
    let colour: RGBColour
    let set: (RGBColour) -> Void

    @State private var panelTarget = ColourPanelTarget()
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            panelTarget.edit(colour, set: set)
        } label: {
            Circle()
                .fill(Color(nsColor: colour.nsColor))
                // A thin edge keeps a circle in the window's own colour visible.
                .overlay(Circle().strokeBorder(.primary.opacity(0.2)))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(title)
    }
}

/// Receives the colours panel's changes while one circle edits its colour. The panel keeps only a
/// weak reference to its target, so the circle holds on to this.
@MainActor
private final class ColourPanelTarget: NSObject {
    private var set: ((RGBColour) -> Void)?

    func edit(_ colour: RGBColour, set: @escaping (RGBColour) -> Void) {
        let panel = NSColorPanel.shared
        // Listens only once the panel shows this colour: as it opens, the panel may pick the colour
        // selected in its own list, which is not the user's choice.
        panel.setTarget(nil)
        panel.showsAlpha = false
        panel.orderFront(nil)
        panel.color = colour.nsColor
        self.set = set
        panel.setTarget(self)
        panel.setAction(#selector(colourDidChange(_:)))
    }

    @objc private func colourDidChange(_ panel: NSColorPanel) {
        if let colour = RGBColour(panel.color) {
            set?(colour)
        }
    }
}
