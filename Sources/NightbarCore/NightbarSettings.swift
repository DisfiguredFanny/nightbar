import Foundation
import Observation

extension Notification.Name {
    /// Posted on the main queue, with the `NightbarSettings` as object, when the colors of
    /// the dark or the light menu bar change.
    static let menuBarColorsDidChange = Notification.Name("NightbarMenuBarColorsDidChange")
}

/// Nightbar's settings, saved in user defaults: the colors the user chose for the dark and the
/// light menu bar, and whether the menu bar icon is hidden. The overlay draws in the colors, the
/// colors window changes them and the status menu shows or hides its icon, all through one store.
@MainActor
@Observable
final class NightbarSettings {
    private enum Key {
        static let isIconHidden = "iconHidden"
        static let isHideIconAlertSuppressed = "hideIconAlertSuppressed"
        static let darkColors = "menuBarColors.dark"
        static let lightColors = "menuBarColors.light"
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var saved: [MenuBarAppearance: MenuBarColors] = [:]

    /// Whether the user hid Nightbar's icon from the menu bar.
    var isIconHidden: Bool {
        didSet { defaults.set(isIconHidden, forKey: Key.isIconHidden) }
    }

    /// Whether the user asked not to be told again how to get the icon back when they hide it.
    var isHideIconAlertSuppressed: Bool {
        didSet { defaults.set(isHideIconAlertSuppressed, forKey: Key.isHideIconAlertSuppressed) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isIconHidden = defaults.bool(forKey: Key.isIconHidden)
        isHideIconAlertSuppressed = defaults.bool(forKey: Key.isHideIconAlertSuppressed)
        for appearance in MenuBarAppearance.allCases {
            saved[appearance] = Self.read(appearance, from: defaults)
        }
    }

    /// The colors saved for the appearance, or the standard ones.
    func colors(for appearance: MenuBarAppearance) -> MenuBarColors {
        saved[appearance] ?? .standard
    }

    /// Saves the colors for the appearance and tells whoever draws in them.
    func setColors(_ colors: MenuBarColors, for appearance: MenuBarAppearance) {
        guard colors != self.colors(for: appearance), let data = try? JSONEncoder().encode(colors) else { return }
        defaults.set(data, forKey: Self.key(for: appearance))
        saved[appearance] = colors
        NotificationCenter.default.post(name: .menuBarColorsDidChange, object: self)
    }

    private static func read(_ appearance: MenuBarAppearance, from defaults: UserDefaults) -> MenuBarColors {
        guard
            let data = defaults.data(forKey: key(for: appearance)),
            let colors = try? JSONDecoder().decode(MenuBarColors.self, from: data)
        else { return .standard }
        return colors
    }

    private static func key(for appearance: MenuBarAppearance) -> String {
        appearance.isDark ? Key.darkColors : Key.lightColors
    }
}
