/// The colors window's view of the colors saved for each menu bar appearance (see
/// `NightbarSettings`), and of the one in use. It reads everything from the settings, so SwiftUI
/// follows their changes through Observation.
@MainActor
final class MenuBarColorsModel {
    private let settings: NightbarSettings

    /// How macOS draws the menu bar now.
    var currentAppearance: MenuBarAppearance {
        settings.menuBarAppearance
    }

    var isNightbarOn: Bool {
        settings.isEnabled
    }

    init(settings: NightbarSettings) {
        self.settings = settings
    }

    func colors(for appearance: MenuBarAppearance) -> MenuBarColors {
        settings.colors(for: appearance)
    }

    func setBackground(_ background: SRGBColor, for appearance: MenuBarAppearance) {
        settings.setColors(
            MenuBarColors(background: background, text: colors(for: appearance).text), for: appearance)
    }

    /// Changes the text color only while the user picks it rather than taking black or white.
    func setText(_ text: SRGBColor, for appearance: MenuBarAppearance) {
        let colors = colors(for: appearance)
        guard colors.text != nil else { return }
        settings.setColors(MenuBarColors(background: colors.background, text: text), for: appearance)
    }

    /// Picking the text color starts from the one shown, so the menu bar does not change.
    func setTextAutomatic(_ isAutomatic: Bool, for appearance: MenuBarAppearance) {
        let colors = colors(for: appearance)
        let text = isAutomatic ? nil : colors.effectiveText
        settings.setColors(MenuBarColors(background: colors.background, text: text), for: appearance)
    }

    func reset(_ appearance: MenuBarAppearance) {
        settings.setColors(.standard, for: appearance)
    }
}
