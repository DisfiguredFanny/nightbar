import Foundation
import Observation

extension Notification.Name {
    /// Posted on the main queue, with the `MenuBarColorsStore` as object, when the colors of
    /// the dark or the light menu bar change.
    static let menuBarColorsDidChange = Notification.Name("NightbarMenuBarColorsDidChange")
}

/// The colors the user chose for the dark and the light menu bar, saved in user defaults. The
/// overlay draws in them and the colors window changes them, both through one store.
@MainActor
@Observable
final class MenuBarColorsStore {
    @ObservationIgnored private let defaults: UserDefaults
    private var saved: [MenuBarAppearance: MenuBarColors] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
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
        appearance.isDark ? "menuBarColors.dark" : "menuBarColors.light"
    }
}
