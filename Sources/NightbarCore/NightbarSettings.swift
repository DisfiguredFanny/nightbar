import AppKit
import Observation

/// Nightbar's settings, saved in user defaults: whether it is on, how round the screen corners
/// are, the colors the user chose for the dark and the light menu bar, whether Nightbar colors the
/// Dock and in which color, and whether the menu bar icon is hidden. Next to them it holds how macOS draws the menu bar now, dark or light, and
/// whether Reduce Transparency is on, which are not saved. The status menu and the colors window
/// change them, and the overlay draws with them, all through one store. SwiftUI follows them
/// through Observation; the overlay hears of each change it redraws for through `onChange`.
@MainActor
@Observable
final class NightbarSettings {
    /// A change the overlay redraws the menu bar for.
    enum Change {
        case isEnabled
        case cornerRadius
        /// The colors of the dark or the light menu bar.
        case colors
        case menuBarAppearance
        case isTransparencyReduced
        case isDockColored
        case dockColors
        case isDockEdgeSolid
    }

    private enum Key {
        static let isEnabled = "nightbarEnabled"
        static let cornerRadius = "cornerRadius"
        static let isDockColored = "dockColored"
        static let dockColors = "dockColors"
        static let isDockEdgeSolid = "dockEdgeSolid"
        static let isIconHidden = "iconHidden"
        static let isHideIconAlertSuppressed = "hideIconAlertSuppressed"
        static let darkColors = "menuBarColors.dark"
        static let lightColors = "menuBarColors.light"
    }

    @ObservationIgnored private let defaults: UserDefaults
    private var saved: [MenuBarAppearance: MenuBarColors] = [:]

    /// Called after each change in `Change`. Setting a property calls it even when the value stays
    /// the same; setting the colors a menu bar or the Dock already has does not. The overlay sets
    /// it, and is the only one that does.
    @ObservationIgnored var onChange: ((Change) -> Void)?

    /// Whether Nightbar draws the menu bar in its colors.
    var isEnabled: Bool {
        didSet {
            defaults.set(isEnabled, forKey: Key.isEnabled)
            onChange?(.isEnabled)
        }
    }

    /// How round the screen corners are.
    var cornerRadius: CornerRadius {
        didSet {
            defaults.set(cornerRadius.rawValue, forKey: Key.cornerRadius)
            onChange?(.cornerRadius)
        }
    }

    /// Whether the Dock takes the menu bar's background color (see `DockBackdrop`).
    var isDockColored: Bool {
        didSet {
            defaults.set(isDockColored, forKey: Key.isDockColored)
            onChange?(.isDockColored)
        }
    }

    /// The color behind the Dock and its opacity, saved only when they differ from the ones before.
    var dockColors: DockColors {
        didSet {
            guard dockColors != oldValue, let data = try? JSONEncoder().encode(dockColors) else { return }
            defaults.set(data, forKey: Key.dockColors)
            onChange?(.dockColors)
        }
    }

    /// Whether the Dock's edges are solid in its color rather than glass (see `DockBackdrop`).
    var isDockEdgeSolid: Bool {
        didSet {
            defaults.set(isDockEdgeSolid, forKey: Key.isDockEdgeSolid)
            onChange?(.isDockEdgeSolid)
        }
    }

    /// How macOS draws the menu bar now, dark or light. `MenuBarAppearanceItem` reports it; it is
    /// not saved.
    var menuBarAppearance = MenuBarAppearance.dark {
        didSet { onChange?(.menuBarAppearance) }
    }

    /// Whether Reduce Transparency is on, so macOS paints the menu bar in a solid color. The
    /// overlay reports when it changes; it is not saved.
    var isTransparencyReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
        didSet { onChange?(.isTransparencyReduced) }
    }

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
        isEnabled = defaults.object(forKey: Key.isEnabled) as? Bool ?? true
        cornerRadius = defaults.string(forKey: Key.cornerRadius).flatMap(CornerRadius.init(rawValue:)) ?? .standard
        isDockColored = defaults.object(forKey: Key.isDockColored) as? Bool ?? true
        dockColors =
            defaults.data(forKey: Key.dockColors).flatMap { try? JSONDecoder().decode(DockColors.self, from: $0) }
            ?? .standard
        isDockEdgeSolid = defaults.object(forKey: Key.isDockEdgeSolid) as? Bool ?? true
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
        onChange?(.colors)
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
