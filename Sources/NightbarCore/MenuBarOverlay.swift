import AppKit

extension Notification.Name {
    /// Posted on the main queue, with the `MenuBarOverlay` as object, when Nightbar is turned on
    /// or off and when macOS switches the menu bar between dark and light.
    static let menuBarOverlayStatusDidChange = Notification.Name("NightbarMenuBarOverlayStatusDidChange")
}

/// Draws the menu bar of every screen, on every Space, in the user's colours: black with white
/// text unless they chose others for a dark or a light menu bar.
///
/// Each screen gets one `ScreenOverlay` per Space. Desktops get theirs ahead of time (see
/// `Spaces`), so the menu bar already has its colours while the user swipes to a desktop for the first
/// time. Without SkyLight, a Space gets its overlay the first time it becomes active, as AppKit
/// can only put a window on the active Space. The Space of a full-screen app gets its overlay when
/// it becomes active, and the active overlays learn when the menu bar is pulled down over a
/// full-screen app (see `ScreenOverlay`).
@MainActor
final class MenuBarOverlay: NSObject {
    private static let enabledKey = "nightbarEnabled"
    private static let cornerRadiusKey = "cornerRadius"

    private let defaults: UserDefaults
    private var screenOverlays: [ScreenOverlay] = []
    private var screenLayouts: [ScreenLayout] = []
    private lazy var revealWatcher = MenuBarRevealWatcher { [weak self] in self?.applyFullScreenApps() }

    /// Whether macOS currently draws the menu bar dark, with white text.
    var isMenuBarDark = true {
        didSet {
            applyShading()
            postStatusChange()
        }
    }

    /// Whether Reduce Transparency is on, so macOS paints the menu bar in a solid colour.
    var isTransparencyReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
        didSet { applyShading() }
    }

    /// Whether Nightbar draws the menu bar in its colours. Saved in user defaults; changing it rebuilds the
    /// overlays and starts or stops watching for full-screen apps.
    var isEnabled: Bool {
        get { defaults.object(forKey: Self.enabledKey) as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: Self.enabledKey)
            updateRevealWatcher()
            rebuild()
            postStatusChange()
        }
    }

    /// How round the screen corners are. Saved in user defaults; changing it rebuilds the overlays.
    var cornerRadius: CornerRadius {
        get { defaults.string(forKey: Self.cornerRadiusKey).flatMap(CornerRadius.init(rawValue:)) ?? .standard }
        set {
            defaults.set(newValue.rawValue, forKey: Self.cornerRadiusKey)
            rebuild()
        }
    }

    private var shading: MenuBarShading {
        .forMenuBar(isDark: isMenuBarDark, isTransparencyReduced: isTransparencyReduced)
    }

    /// The colours for the menu bar macOS draws now, dark or light.
    private var colours: MenuBarColours {
        colours(forDark: isMenuBarDark)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        super.init()
    }

    /// Covers the screens' Spaces and starts following changes to screens and Spaces.
    func start() {
        for name in [NSApplication.didChangeScreenParametersNotification, NSWindow.didChangeScreenProfileNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(screensDidChange), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spacesDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(spacesDidChange), name: .spacesDidChange, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(accessibilityDisplayOptionsDidChange),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        Spaces.startObservingChanges()
        updateRevealWatcher()
        screenLayouts = ScreenLayout.current
        rebuild()
    }

    // MARK: - Overlays

    /// Drops the overlays of every Space and covers the Spaces again, so they match the current
    /// screens and settings.
    private func rebuild() {
        for overlay in screenOverlays {
            overlay.close()
        }
        screenOverlays = []
        coverSpaces()
    }

    /// Gives the active Space and the other desktops of every screen exactly one overlay, and
    /// gives each overlay the behaviour of its Space.
    private func coverSpaces() {
        guard isEnabled else { return }
        let displaySpaces = Spaces.displaySpaces
        for screen in NSScreen.screens {
            let spaces = displaySpaces.flatMap { Spaces.spaces(of: screen, in: $0) }
            coverActiveSpace(of: screen, spaces)
            if let spaces {
                coverOtherDesktops(of: screen, spaces)
            }
        }
        for overlay in screenOverlays {
            overlay.updateBehavior()
        }
        // The watcher may not have read the window list since the Space changed. A reading from
        // the Space before would hide the new Space's contrast layer, or show it over an app.
        revealWatcher.readWindowList()
        applyFullScreenApps()
    }

    /// The kind of the active Space comes from the window server. Without SkyLight every Space
    /// counts as a desktop, and its overlay hides its corners and contrast layer while an app in
    /// full screen covers the screen (see `MenuBarRevealWatcher`), so it never keeps a kind that
    /// stopped being true.
    private func coverActiveSpace(of screen: NSScreen, _ spaces: DisplaySpaces?) {
        let overlays = screenOverlays.filter { $0.displayID == screen.displayID && $0.isOnActiveSpace }
        let kind = spaces?.currentSpaceKind ?? .desktop
        guard !keepOneOverlay(of: kind, among: overlays) else { return }

        screenOverlays.append(
            ScreenOverlay(screen: screen, kind: kind, cornerRadius: cornerRadius, shading: shading, colours: colours))
    }

    /// Covers the desktops the screen does not show now, so they have their colours before the user
    /// first swipes to them. The active Space is left to `coverActiveSpace`.
    private func coverOtherDesktops(of screen: NSScreen, _ spaces: DisplaySpaces) {
        for space in spaces.desktopIDs where space != spaces.currentSpaceID {
            let overlays = screenOverlays.filter { $0.displayID == screen.displayID && $0.spaceID == space }
            guard !keepOneOverlay(of: .desktop, among: overlays) else { continue }

            screenOverlays.append(
                ScreenOverlay(
                    screen: screen, kind: .desktop, cornerRadius: cornerRadius, shading: shading, colours: colours,
                    space: space))
        }
    }

    /// Keeps the first of the overlays made for this kind of Space and removes all others. Returns
    /// false when none was made for it, so the Space needs a new one.
    ///
    /// When the user removes a Space, or leaves a full-screen app, macOS moves the windows of
    /// that Space to another one, which then has two overlays. Two contrast layers would remap the
    /// menu bar twice, and an overlay from a full-screen Space lacks the corners.
    private func keepOneOverlay(of kind: SpaceKind, among overlays: [ScreenOverlay]) -> Bool {
        let kept = overlays.first { $0.kind == kind }
        removeOverlays(overlays.filter { $0 !== kept })
        return kept != nil
    }

    /// Tells the overlays on the active Spaces whether an app in full screen covers their screen,
    /// and whether their menu bar is pulled down over it. Overlays of other Spaces keep whether an
    /// app covered their screen when it last showed, so they slide back in without corners over
    /// the app, and their menu bar is not pulled down.
    private func applyFullScreenApps() {
        let covered = revealWatcher.coveredDisplayIDs
        let revealed = revealWatcher.revealedDisplayIDs
        for overlay in screenOverlays {
            guard overlay.isOnActiveSpace, let displayID = overlay.displayID else {
                overlay.setMenuBarRevealed(false)
                continue
            }
            overlay.setCoveredByFullScreenApp(covered.contains(displayID))
            overlay.setMenuBarRevealed(revealed.contains(displayID))
        }
    }

    /// Watches for full-screen apps only while Nightbar draws the menu bar in its colours.
    private func updateRevealWatcher() {
        if isEnabled {
            revealWatcher.start()
        } else {
            revealWatcher.stop()
        }
    }

    private func applyShading() {
        let shading = shading
        let colours = colours
        for overlay in screenOverlays {
            overlay.setShading(shading, colours: colours)
        }
    }

    private func postStatusChange() {
        NotificationCenter.default.post(name: .menuBarOverlayStatusDidChange, object: self)
    }

    private func removeOverlays(_ overlays: [ScreenOverlay]) {
        for overlay in overlays {
            overlay.close()
        }
        screenOverlays.removeAll { overlay in overlays.contains { $0 === overlay } }
    }
}

// MARK: - Notifications

extension MenuBarOverlay {
    /// The user switched, added or removed a Space.
    @objc private func spacesDidChange(_: Notification) {
        coverSpaces()
    }

    /// The user turned Reduce Transparency, or another display option, on or off.
    @objc private func accessibilityDisplayOptionsDidChange(_: Notification) {
        isTransparencyReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    /// macOS posts these for many reasons. Rebuilding drops the overlays of the other Spaces, so
    /// it only happens when a screen, its menu bar or its colour profile really changed. The
    /// contrast layer draws its colours in the screen's colour space.
    @objc private func screensDidChange(_: Notification) {
        let layouts = ScreenLayout.current
        guard layouts != screenLayouts else { return }
        screenLayouts = layouts
        rebuild()
    }
}

// MARK: - Colours

extension MenuBarOverlay {
    /// The colours the user chose for a dark or a light menu bar, saved in user defaults, or the
    /// standard ones.
    func colours(forDark isDark: Bool) -> MenuBarColours {
        guard
            let data = defaults.data(forKey: Self.coloursKey(forDark: isDark)),
            let colours = try? JSONDecoder().decode(MenuBarColours.self, from: data)
        else { return .standard }
        return colours
    }

    /// Saves the colours for a dark or a light menu bar, and draws the menu bar in them if macOS
    /// draws it that way now.
    func setColours(_ colours: MenuBarColours, forDark isDark: Bool) {
        guard let data = try? JSONEncoder().encode(colours) else { return }
        defaults.set(data, forKey: Self.coloursKey(forDark: isDark))
        applyShading()
    }

    private static func coloursKey(forDark isDark: Bool) -> String {
        isDark ? "menuBarColours.dark" : "menuBarColours.light"
    }
}

/// The parts of a screen that decide where its overlay windows go, and in which colours.
private struct ScreenLayout: Equatable {
    let displayID: CGDirectDisplayID?
    let frame: CGRect
    let menuBarFrame: CGRect
    let reservesSpaceForMenuBar: Bool
    let colourProfile: Data?

    @MainActor
    static var current: [Self] {
        NSScreen.screens.map {
            Self(
                displayID: $0.displayID, frame: $0.frame,
                menuBarFrame: $0.menuBarFrame, reservesSpaceForMenuBar: $0.reservesSpaceForMenuBar,
                colourProfile: $0.colorSpace?.iccProfileData
            )
        }
    }
}
