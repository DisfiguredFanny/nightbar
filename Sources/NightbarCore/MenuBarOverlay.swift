import AppKit

/// Draws the menu bar of every screen, on every Space, in the user's colors: black with white
/// text unless they chose others for a dark or a light menu bar.
///
/// Each screen gets one `ScreenOverlay` per Space, which `SpaceCoverage` makes, keeps and closes
/// as the screens and their Spaces change. This applies the settings to the overlays, and follows
/// the notifications that may change the screens, the Spaces or the display options. The active
/// overlays learn when the menu bar is pulled down over a full-screen app (see `ScreenOverlay`).
/// When the user asks for it, the Dock takes a color too: its own, or the menu bar's background
/// color (see `DockBackdrop`).
@MainActor
final class MenuBarOverlay: NSObject {
    private let settings: NightbarSettings
    private let windowServer: any WindowServer
    private var screenLayouts: [ScreenLayout] = []
    /// Nil where the Dock cannot be followed (see `DockBackdrop.make(windowServer:)`).
    private let dockBackdrop: DockBackdrop?
    private lazy var revealWatcher = MenuBarRevealWatcher(windowServer: windowServer) { [weak self] in
        self?.fullScreenAppsDidChange()
    }
    private lazy var coverage: SpaceCoverage<NSScreen> = SpaceCoverage(
        windowServer: windowServer, fullScreenApps: revealWatcher,
        // The coverage belongs to this object, so it never makes an overlay after this is gone.
        makeOverlay: { [unowned self] in makeOverlay(on: $0, kind: $1, space: $2) })

    /// Whether Nightbar draws the menu bar in its colors (see `settingDidChange`).
    private var isEnabled: Bool {
        settings.isEnabled
    }

    private var cornerRadius: CornerRadius {
        settings.cornerRadius
    }

    init(settings: NightbarSettings, windowServer: any WindowServer = WindowServerFactory.system) {
        self.settings = settings
        self.windowServer = windowServer
        dockBackdrop = DockBackdrop.make(windowServer: windowServer)
        super.init()
        settings.onChange = { [weak self] change in self?.settingDidChange(change) }
    }

    /// Covers the screens' Spaces and starts following changes to screens and Spaces.
    func start() {
        // Each strip asks AppKit for the screen profile notification (see `ScreenOverlay`).
        for name in [NSApplication.didChangeScreenParametersNotification, NSWindow.didChangeScreenProfileNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(screensDidChange), name: name, object: nil)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(spacesDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(accessibilityDisplayOptionsDidChange),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil
        )
        // Nightbar follows added and removed Spaces for as long as it runs.
        _ = windowServer.onSpacesChange { [weak self] in self?.coverSpaces() }
        updateRevealWatcher()
        screenLayouts = ScreenLayout.current
        rebuild()
        dockBackdrop?.setEdgeSolid(settings.isDockEdgeSolid)
        applyDockColor()
        updateDockBackdrop()
    }

    // MARK: - Overlays

    /// Drops the overlays of every Space and covers the Spaces again, so they match the current
    /// screens and settings.
    private func rebuild() {
        coverage.closeOverlays()
        coverSpaces()
    }

    /// Covers the Spaces of the screens there are now, while Nightbar draws the menu bar in its
    /// colors.
    private func coverSpaces() {
        guard isEnabled else { return }
        coverage.cover(NSScreen.screens)
    }

    /// An overlay in the current corner radius, shading and colors.
    private func makeOverlay(on screen: NSScreen, kind: SpaceKind, space: SpaceID?) -> any SpaceOverlay {
        ScreenOverlay(
            screen: screen, kind: kind, cornerRadius: cornerRadius, shading: shading, colors: colors,
            windowServer: windowServer, space: space)
    }

    /// Watches for full-screen apps only while Nightbar draws the menu bar in its colors.
    private func updateRevealWatcher() {
        if isEnabled {
            revealWatcher.start()
        } else {
            revealWatcher.stop()
        }
    }

    /// Tells the overlays, and the shape behind the Dock, what the watcher now reports.
    private func fullScreenAppsDidChange() {
        coverage.fullScreenAppsDidChange()
        dockBackdrop?.setFullScreenDisplayIDs(revealWatcher.fullScreenDisplayIDs)
    }

    /// Colors the Dock while Nightbar is on and the user wants the Dock colored.
    private func updateDockBackdrop() {
        if isEnabled, settings.isDockColored {
            dockBackdrop?.setFullScreenDisplayIDs(revealWatcher.fullScreenDisplayIDs)
            dockBackdrop?.start()
        } else {
            dockBackdrop?.stop()
        }
    }
}

// MARK: - Shading and colors

extension MenuBarOverlay {
    private var shading: MenuBarShading {
        .forMenuBar(isDark: settings.menuBarAppearance.isDark, isTransparencyReduced: settings.isTransparencyReduced)
    }

    /// The colors for the menu bar macOS draws now, dark or light.
    private var colors: MenuBarColors {
        settings.colors(for: settings.menuBarAppearance)
    }

    private func applyShading() {
        coverage.setShading(shading)
    }

    private func applyColors() {
        coverage.setColors(colors)
        applyDockColor()
    }

    /// The Dock takes the color the user chose for it, or else the menu bar's background color.
    private func applyDockColor() {
        let dockColors = settings.dockColors
        dockBackdrop?.setColor(
            dockColors.effectiveColor(menuBarBackground: colors.background), opacity: dockColors.opacity)
    }
}

// MARK: - Settings

extension MenuBarOverlay {
    /// Turning Nightbar on or off starts or stops watching for full-screen apps and rebuilds the
    /// overlays, and so does a new corner radius. It also starts or stops coloring the Dock, as
    /// does the Dock's own setting. New colors apply at once if they are for the
    /// menu bar macOS draws now. When macOS switches the menu bar between dark and light, the
    /// overlays take the colors and the shading of the other one.
    private func settingDidChange(_ change: NightbarSettings.Change) {
        switch change {
        case .isEnabled:
            updateRevealWatcher()
            rebuild()
            updateDockBackdrop()
        case .isDockColored:
            updateDockBackdrop()
        case .dockColors:
            applyDockColor()
        case .isDockEdgeSolid:
            dockBackdrop?.setEdgeSolid(settings.isDockEdgeSolid)
        case .cornerRadius:
            rebuild()
        case .colors:
            applyColors()
        case .menuBarAppearance:
            applyColors()
            applyShading()
        case .isTransparencyReduced:
            applyShading()
        }
    }
}

// MARK: - Notifications

extension MenuBarOverlay {
    /// The user switched to another Space.
    @objc private func spacesDidChange(_: Notification) {
        coverSpaces()
    }

    /// The user turned Reduce Transparency, or another display option, on or off.
    @objc private func accessibilityDisplayOptionsDidChange(_: Notification) {
        settings.isTransparencyReduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
    }

    /// macOS posts these for many reasons. Rebuilding drops the overlays of the other Spaces, so
    /// it only happens when a screen, its menu bar or its color profile really changed. The shape
    /// behind the Dock is cheap to place again, so it always is. The
    /// contrast layer draws its colors in the screen's color space.
    @objc private func screensDidChange(_: Notification) {
        dockBackdrop?.screensDidChange()
        let layouts = ScreenLayout.current
        guard layouts != screenLayouts else { return }
        screenLayouts = layouts
        rebuild()
    }
}

/// The parts of a screen that decide where its overlay windows go, and in which colors.
private struct ScreenLayout: Equatable {
    let displayID: CGDirectDisplayID?
    let frame: CGRect
    let menuBarFrame: CGRect
    let reservesSpaceForMenuBar: Bool
    let colorProfile: Data?

    @MainActor
    static var current: [Self] {
        NSScreen.screens.map {
            Self(
                displayID: $0.displayID, frame: $0.frame,
                menuBarFrame: $0.menuBarFrame, reservesSpaceForMenuBar: $0.reservesSpaceForMenuBar,
                colorProfile: $0.colorSpace?.iccProfileData
            )
        }
    }
}
