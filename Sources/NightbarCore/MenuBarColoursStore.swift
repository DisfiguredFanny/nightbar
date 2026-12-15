import Foundation
import Observation

extension Notification.Name {
    /// Posted on the main queue, with the `MenuBarColoursStore` as object, when the colours of
    /// the dark or the light menu bar change.
    static let menuBarColoursDidChange = Notification.Name("NightbarMenuBarColoursDidChange")
}

/// The colours the user chose for the dark and the light menu bar, saved in user defaults. The
/// overlay draws in them and the colours window changes them, both through one store.
@MainActor
@Observable
final class MenuBarColoursStore {
    @ObservationIgnored private let defaults: UserDefaults
    private var saved: [MenuBarAppearance: MenuBarColours] = [:]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        for appearance in MenuBarAppearance.allCases {
            saved[appearance] = Self.read(appearance, from: defaults)
        }
    }

    /// The colours saved for the appearance, or the standard ones.
    func colours(for appearance: MenuBarAppearance) -> MenuBarColours {
        saved[appearance] ?? .standard
    }

    /// Saves the colours for the appearance and tells whoever draws in them.
    func setColours(_ colours: MenuBarColours, for appearance: MenuBarAppearance) {
        guard colours != self.colours(for: appearance), let data = try? JSONEncoder().encode(colours) else { return }
        defaults.set(data, forKey: Self.key(for: appearance))
        saved[appearance] = colours
        NotificationCenter.default.post(name: .menuBarColoursDidChange, object: self)
    }

    private static func read(_ appearance: MenuBarAppearance, from defaults: UserDefaults) -> MenuBarColours {
        guard
            let data = defaults.data(forKey: key(for: appearance)),
            let colours = try? JSONDecoder().decode(MenuBarColours.self, from: data)
        else { return .standard }
        return colours
    }

    private static func key(for appearance: MenuBarAppearance) -> String {
        appearance.isDark ? "menuBarColours.dark" : "menuBarColours.light"
    }
}
