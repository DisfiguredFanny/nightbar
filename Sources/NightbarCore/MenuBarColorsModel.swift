/// The colors window's view of the colors saved for each menu bar appearance (see
/// `NightbarSettings`), of the one in use, and of the Dock's color. It reads everything from the
/// settings, so SwiftUI follows their changes through Observation.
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

    /// Whether Nightbar can color the Dock on this Mac (see `DockBackdrop.isAvailable`).
    let isDockAvailable: Bool

    init(settings: NightbarSettings, isDockAvailable: Bool = DockBackdrop.isAvailable) {
        self.settings = settings
        self.isDockAvailable = isDockAvailable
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

// MARK: - Dock

extension MenuBarColorsModel {
    var isDockColored: Bool {
        get { settings.isDockColored }
        set { settings.isDockColored = newValue }
    }

    var isDockEdgeSolid: Bool {
        get { settings.isDockEdgeSolid }
        set { settings.isDockEdgeSolid = newValue }
    }

    var dockColors: DockColors {
        settings.dockColors
    }

    /// The color the Dock takes now: its own, or the background of the menu bar in use.
    var effectiveDockColor: SRGBColor {
        dockColors.effectiveColor(menuBarBackground: colors(for: currentAppearance).background)
    }

    /// Picking the Dock's own color starts from the one shown, so the Dock does not change.
    func setDockMatchesMenuBar(_ matches: Bool) {
        let color = matches ? nil : effectiveDockColor
        settings.dockColors = DockColors(color: color, opacity: dockColors.opacity)
    }

    /// Changes the Dock's color only while it has its own rather than the menu bar's.
    func setDockColor(_ color: SRGBColor) {
        guard dockColors.color != nil else { return }
        settings.dockColors = DockColors(color: color, opacity: dockColors.opacity)
    }

    /// How much of the Dock's own look shows through, from 0 to 1.
    func setDockTransparency(_ transparency: Float) {
        settings.dockColors = DockColors(color: dockColors.color, opacity: 1 - transparency)
    }

    func resetDock() {
        settings.dockColors = .standard
    }
}
