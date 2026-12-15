import Foundation
import Observation

/// The colors window's view of the colors saved for each menu bar appearance (see
/// `MenuBarColorsStore`), and of the one in use.
@MainActor
@Observable
final class MenuBarColorsModel {
    private let overlay: MenuBarOverlay
    private let colorStore: MenuBarColorsStore
    @ObservationIgnored private var statusObserver: NSObjectProtocol?

    /// How macOS draws the menu bar now.
    private(set) var currentAppearance = MenuBarAppearance.dark
    private(set) var isNightbarOn = true

    init(overlay: MenuBarOverlay, colorStore: MenuBarColorsStore) {
        self.overlay = overlay
        self.colorStore = colorStore
        readStatus()
        statusObserver = NotificationCenter.default.addObserver(
            forName: .menuBarOverlayStatusDidChange, object: overlay, queue: .main
        ) { [weak self] _ in
            // Posted on the main queue, as asked.
            MainActor.assumeIsolated { self?.readStatus() }
        }
    }

    isolated deinit {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
        }
    }

    func colors(for appearance: MenuBarAppearance) -> MenuBarColors {
        colorStore.colors(for: appearance)
    }

    func setBackground(_ background: SRGBColor, for appearance: MenuBarAppearance) {
        colorStore.setColors(
            MenuBarColors(background: background, text: colors(for: appearance).text), for: appearance)
    }

    /// Changes the text color only while the user picks it rather than taking black or white.
    func setText(_ text: SRGBColor, for appearance: MenuBarAppearance) {
        let colors = colors(for: appearance)
        guard colors.text != nil else { return }
        colorStore.setColors(MenuBarColors(background: colors.background, text: text), for: appearance)
    }

    /// Picking the text color starts from the one shown, so the menu bar does not change.
    func setTextAutomatic(_ isAutomatic: Bool, for appearance: MenuBarAppearance) {
        let colors = colors(for: appearance)
        let text = isAutomatic ? nil : colors.effectiveText
        colorStore.setColors(MenuBarColors(background: colors.background, text: text), for: appearance)
    }

    func reset(_ appearance: MenuBarAppearance) {
        colorStore.setColors(.standard, for: appearance)
    }

    private func readStatus() {
        currentAppearance = overlay.menuBarAppearance
        isNightbarOn = overlay.isEnabled
    }
}
