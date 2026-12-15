import AppKit
import SwiftUI

/// A color drawn as a circle, like the color choices in System Settings. Clicking it opens the
/// colors panel to change it.
struct ColorCircle: View {
    let title: LocalizedStringKey
    let color: SRGBColor
    let set: (SRGBColor) -> Void

    @State private var panelTarget = ColorPanelTarget()
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            panelTarget.edit(color, set: set)
        } label: {
            Circle()
                .fill(Color(nsColor: color.nsColor))
                // A thin edge keeps a circle in the window's own color visible.
                .overlay(Circle().strokeBorder(.primary.opacity(0.2)))
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityLabel(title)
    }
}

/// Receives the colors panel's changes while one circle edits its color. The panel keeps only a
/// weak reference to its target, so the circle holds on to this.
@MainActor
private final class ColorPanelTarget: NSObject {
    private var set: ((SRGBColor) -> Void)?

    func edit(_ color: SRGBColor, set: @escaping (SRGBColor) -> Void) {
        let panel = NSColorPanel.shared
        // Listens only once the panel shows this color: as it opens, the panel may pick the color
        // selected in its own list, which is not the user's choice.
        panel.setTarget(nil)
        panel.showsAlpha = false
        panel.orderFront(nil)
        panel.color = color.nsColor
        self.set = set
        panel.setTarget(self)
        panel.setAction(#selector(colorDidChange(_:)))
    }

    @objc private func colorDidChange(_ panel: NSColorPanel) {
        if let color = SRGBColor(panel.color) {
            set?(color)
        }
    }
}
