import Foundation
import Observation

/// A menu bar as macOS draws it, picked from the wallpaper: dark with white text, or light with
/// black text. Each has its own colours.
enum MenuBarAppearance: CaseIterable {
    case dark, light

    var isDark: Bool { self == .dark }
}

/// The colours window's view of the colours saved for each menu bar appearance, and of the one
/// in use.
@MainActor
@Observable
final class MenuBarColoursModel {
    private let overlay: MenuBarOverlay
    private var savedColours: [MenuBarAppearance: MenuBarColours] = [:]
    @ObservationIgnored private var statusObserver: NSObjectProtocol?

    /// How macOS draws the menu bar now.
    private(set) var currentAppearance = MenuBarAppearance.dark
    private(set) var isNightbarOn = true

    init(overlay: MenuBarOverlay) {
        self.overlay = overlay
        reload()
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

    /// Reads the saved colours again, which may have changed while the window was closed.
    func reload() {
        for appearance in MenuBarAppearance.allCases {
            savedColours[appearance] = overlay.colours(forDark: appearance.isDark)
        }
        readStatus()
    }

    func colours(for appearance: MenuBarAppearance) -> MenuBarColours {
        savedColours[appearance] ?? .standard
    }

    func setBackground(_ background: RGBColour, for appearance: MenuBarAppearance) {
        save(MenuBarColours(background: background, text: colours(for: appearance).text), for: appearance)
    }

    /// Changes the text colour only while the user picks it rather than taking black or white.
    func setText(_ text: RGBColour, for appearance: MenuBarAppearance) {
        let colours = colours(for: appearance)
        guard colours.text != nil else { return }
        save(MenuBarColours(background: colours.background, text: text), for: appearance)
    }

    /// Picking the text colour starts from the one shown, so the menu bar does not change.
    func setTextAutomatic(_ isAutomatic: Bool, for appearance: MenuBarAppearance) {
        let colours = colours(for: appearance)
        let text = isAutomatic ? nil : colours.effectiveText
        save(MenuBarColours(background: colours.background, text: text), for: appearance)
    }

    func reset(_ appearance: MenuBarAppearance) {
        save(.standard, for: appearance)
    }

    private func save(_ colours: MenuBarColours, for appearance: MenuBarAppearance) {
        guard colours != self.colours(for: appearance) else { return }
        savedColours[appearance] = colours
        overlay.setColours(colours, forDark: appearance.isDark)
    }

    private func readStatus() {
        currentAppearance = overlay.isMenuBarDark ? .dark : .light
        isNightbarOn = overlay.isEnabled
    }
}
