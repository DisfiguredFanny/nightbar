import AppKit

/// The windows that draw the menu bar of one screen on one Space in the user's colors, black with
/// white text unless they chose others (see `MenuBarColors`): a strip in the background color
/// behind the menu bar, a backing right under it, a contrast layer over it, and black rounded
/// corners below it, whatever the colors.
///
/// macOS picks the menu bar's colors from the wallpaper and ignores windows: on a light wallpaper
/// it draws black text and lays a grey gradient under the menu bar. So the backing, just below the
/// menu bar and above that gradient, gives the menu bar a background Nightbar knows: white under
/// black text, black under white text. The contrast layer over the menu bar then remaps its colors
/// to black with white text (see `MenuBarShading`), drawn in the user's colors (see
/// `ColorRemap.Palette`). It turns the backing into the background color as well, so a menu bar
/// that slides in or out, as it does when an app goes in or out of full screen, slides over it.
///
/// The strip sits just above the wallpaper, below desktop icons and windows. It shows the
/// background color where the backing does not, such as at the top of a desktop in the moment
/// before Nightbar sees that a full-screen app left it.
///
/// The corners sit above windows, so the screen area below the menu bar looks like a rounded
/// rectangle even when a window fills it. They stay below menus, so menus are never cut off.
///
/// The windows belong to one Space, the active one or one given when they are made, so they
/// slide in and out with it when the user swipes between Spaces. Windows that join all Spaces
/// only move to the new Space once the swipe ends, so during it the menu bar would show its own
/// colors.
///
/// A full-screen app has macOS hide the menu bar, which slides down over the app when the pointer
/// reaches the top of the screen. macOS then paints a slice of the wallpaper behind it, which
/// hides the backing, so meanwhile the contrast layer reads the menu bar relative to the
/// wallpaper and remaps the wallpaper to the background color (see `MenuBarRevealWatcher` and
/// `MenuBarShading.remapOverWallpaper`). On the Space of a full-screen app, and on a desktop while an app in
/// full screen covers it, the backing and the contrast layer show only then, and the corners never:
/// they would cover the top of the app.
///
/// The backing and the contrast layer are two windows, and the screen may show a change to one a
/// frame before a change to the other. Out of step, the contrast layer would turn the app or the
/// strip white, or leave the backing white. So they change while the contrast layer turns
/// everything the background color, for a few frames (see `switchLook(to:)`).
@MainActor
final class ScreenOverlay {
    /// The window level of the strip: just above the wallpaper, below desktop icons and windows.
    static let stripLevel = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    /// The window level of the backing: just below the menu bar, above the windows of apps and the
    /// window called "underbelly", in which macOS lays its grey over the menu bar.
    static let backingLevel = NSWindow.Level(NSWindow.Level.mainMenu.rawValue - 1)
    private static let cornerLevel = NSWindow.Level.statusBar
    /// Above the menu bar and its icons, below menus.
    static let contrastLevel = NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1)
    /// How many frames each step of `switchLook(to:)` waits for the screen to show the step before.
    private static let framesPerSwitchStep = 2
    /// The longest a step of `switchLook(to:)` waits, in seconds, should the screen stop refreshing.
    private static let switchStepTimeout: TimeInterval = 0.1

    /// How a window behaves while its Space is not shown: it slides in with the Space when the
    /// user swipes to it. A transient window would only appear once the swipe ends, and showing
    /// one would move it to the active Space.
    static let inactiveSpaceBehavior: NSWindow.CollectionBehavior = [.stationary, .ignoresCycle]
    /// How a window behaves while its Space is shown: Mission Control hides it, so it never
    /// colors or rounds the Mission Control view. A stationary window would stay on top of it.
    static let activeSpaceBehavior: NSWindow.CollectionBehavior = [.transient, .ignoresCycle]

    let displayID: CGDirectDisplayID?
    /// The kind of Space the windows were made for.
    let kind: SpaceKind
    /// The color space of the screen, which the contrast layer's palette is in.
    private let colorSpace: NSColorSpace
    private let strip: NSWindow
    /// Made with the contrast layer, which it is there for.
    private let backing: NSWindow?
    private let contrastLayer: NSWindow?
    /// Made with the contrast layer, over its last row (see `addBottomEdgeCover(to:)`).
    private let bottomEdgeCover: NSView?
    private let corners: [NSWindow]
    private var shading: MenuBarShading
    private var colors: MenuBarColors
    /// Whether macOS has pulled the menu bar down over a full-screen app.
    private var isMenuBarRevealed = false
    /// Whether an app in full screen covers the screen, as VLC does on a desktop.
    private var isCoveredByFullScreenApp = false
    /// The look the backing and the contrast layer show, or switch to now; nil while they hide.
    private var look: Look?
    private var lookSwitch: Task<Void, Never>?

    /// Whether the screen shows an app in full screen, on a Space of its own or on a desktop.
    private var showsFullScreenApp: Bool {
        kind == .fullScreen || isCoveredByFullScreenApp
    }

    /// The look the menu bar needs now (see `Look.needed`). Nil on a screen without a contrast layer.
    private var neededLook: Look? {
        guard let remapView else { return nil }
        return Look.needed(
            showsFullScreenApp: showsFullScreenApp, isRevealed: isMenuBarRevealed, shading: shading,
            rowCount: remapView.remaps.count)
    }

    private var remapView: ColorRemapView? {
        contrastLayer?.contentView as? ColorRemapView
    }

    /// Whether the windows are on the Space their screen shows now.
    var isOnActiveSpace: Bool {
        strip.isOnActiveSpace
    }

    /// The Space the windows are on, or nil when the window server does not tell (see `WindowServer`).
    func spaceID(in windowServer: any WindowServer) -> SpaceID? {
        windowServer.spaceIDs(of: strip).first
    }

    /// The windows from bottom to top: the strip and the backing first, so the contrast layer never
    /// sits over a menu bar without them. That would flash for a frame.
    private var windowsInShowingOrder: [NSWindow] {
        [strip] + [backing, contrastLayer].compactMap { $0 } + corners
    }

    /// Shows the windows on the active Space, or on `space` when given. That Space may be one the
    /// user has not visited yet.
    init(
        screen: NSScreen, kind: SpaceKind, cornerRadius: CornerRadius, shading: MenuBarShading,
        colors: MenuBarColors, windowServer: any WindowServer, space: SpaceID? = nil
    ) {
        displayID = screen.displayID
        self.kind = kind
        colorSpace = screen.colorSpace ?? .sRGB
        self.shading = shading
        self.colors = colors
        strip = Self.makeStrip(for: screen)
        contrastLayer = Self.makeContrastLayer(for: screen, kind: kind, shading: shading)
        bottomEdgeCover = contrastLayer.map(Self.addBottomEdgeCover)
        backing = contrastLayer.map { _ in Self.makeBacking(for: screen, shading: shading) }
        corners = kind == .desktop ? Self.makeCorners(for: screen, radius: cornerRadius.points) : []
        drawInColors()
        look = neededLook
        remapView?.isHidden = look == nil
        backing?.contentView?.isHidden = look == nil
        show(on: space, using: windowServer)
    }

    /// Remaps the contrast layer, and changes the backing, for the greys macOS now draws the menu
    /// bar in, in steps (see `switchLook(to:)`).
    func setShading(_ shading: MenuBarShading) {
        self.shading = shading
        updateLook()
    }

    /// Draws the menu bar in `colors`. They change the contrast layer's palette but not the
    /// backing, so they need no steps and take effect at once.
    func setColors(_ colors: MenuBarColors) {
        guard colors != self.colors else { return }
        self.colors = colors
        drawInColors()
    }

    /// Shows the backing and the contrast layer over a full-screen app while macOS pulls the menu
    /// bar down over it, remapped for the wallpaper macOS paints behind the menu bar, and hides them
    /// once it slid away.
    func setMenuBarRevealed(_ isRevealed: Bool) {
        guard isRevealed != isMenuBarRevealed else { return }
        isMenuBarRevealed = isRevealed
        updateLook()
    }

    /// Hides the corners while an app in full screen covers the screen, and the backing and the
    /// contrast layer too unless the menu bar is pulled down: they would cover the top of the app.
    func setCoveredByFullScreenApp(_ isCovered: Bool) {
        guard isCovered != isCoveredByFullScreenApp else { return }
        isCoveredByFullScreenApp = isCovered
        for corner in corners {
            corner.contentView?.isHidden = isCovered
        }
        updateLook()
    }

    /// Makes the windows transient while their Space is shown and stationary while it is not (see
    /// `activeSpaceBehavior`). Call it whenever the active Space changes.
    func updateBehavior() {
        let behavior = isOnActiveSpace ? Self.activeSpaceBehavior : Self.inactiveSpaceBehavior
        for window in windowsInShowingOrder where window.collectionBehavior != behavior {
            window.collectionBehavior = behavior
        }
    }

    /// Hides the windows in the opposite order of showing them.
    func close() {
        lookSwitch?.cancel()
        for window in windowsInShowingOrder.reversed() {
            window.orderOut(nil)
        }
    }

    /// Puts the windows on their Space before showing them, so they never appear on the active one.
    /// They are shown stationary, so they stay on that Space, and only then get the behaviour of
    /// their Space.
    private func show(on space: SpaceID?, using windowServer: any WindowServer) {
        if let space {
            windowServer.move(windowsInShowingOrder, to: space)
        }
        for window in windowsInShowingOrder {
            window.orderFrontRegardless()
        }
        updateBehavior()
    }

    /// Starts switching to the look the menu bar needs now, unless it shows or switches to it
    /// already. A new switch takes over from one still running.
    private func updateLook() {
        let neededLook = neededLook
        guard neededLook != look else { return }
        look = neededLook
        lookSwitch?.cancel()
        lookSwitch = Task { [weak self] in await self?.switchLook(to: neededLook) }
    }

    /// Switches the backing and the contrast layer to `look`, or hides them when it is nil, in
    /// steps the screen shows one after the other: first the contrast layer turns everything
    /// black, drawn in the background color, then the backing changes below it, then the
    /// contrast layer takes its new remaps or hides. Every step changes one window, so the screen
    /// never shows them out of step.
    private func switchLook(to look: Look?) async {
        guard !Task.isCancelled, let remapView, let backingView = backing?.contentView else { return }
        remapView.remaps = Array(repeating: .black, count: remapView.remaps.count)
        remapView.isHidden = false
        guard await waitForScreen() else { return }

        if let look {
            backingView.layer?.backgroundColor = Self.color(look.backing)
        }
        backingView.isHidden = look == nil
        guard await waitForScreen() else { return }

        if let look {
            remapView.reading = look.reading
            remapView.remaps = look.remaps
        } else {
            remapView.isHidden = true
        }
    }

    /// Waits for the screen to show the step before, counting its frames rather than guessing its
    /// refresh rate. False when a new switch took over meanwhile.
    private func waitForScreen() async -> Bool {
        if let screen = strip.screen {
            await FrameWaiter.wait(frames: Self.framesPerSwitchStep, on: screen, timeout: Self.switchStepTimeout)
        } else {
            try? await Task.sleep(for: .seconds(Self.switchStepTimeout))
        }
        return !Task.isCancelled
    }

    private static func color(_ white: Float) -> CGColor {
        CGColor(gray: CGFloat(white), alpha: 1)
    }
}

// MARK: - Look

extension ScreenOverlay {
    /// What the backing and the contrast layer show over the menu bar.
    struct Look: Equatable {
        /// The grey of the backing.
        let backing: Float
        /// How the contrast layer reads the menu bar.
        let reading: ColorRemapView.Reading
        /// The remap of each row of the contrast layer.
        let remaps: [ColorRemap]

        /// The look the menu bar needs: always one on a desktop, over a full-screen app (on a Space
        /// of its own, or covering a desktop) only while the menu bar is pulled down over it. Nil
        /// while the backing and the contrast layer hide.
        static func needed(
            showsFullScreenApp: Bool, isRevealed: Bool, shading: MenuBarShading, rowCount: Int
        ) -> Self? {
            guard isRevealed else {
                guard !showsFullScreenApp else { return nil }
                return Self(backing: shading.backing, reading: .asIs, remaps: shading.remaps(rowCount: rowCount))
            }
            return Self(
                backing: shading.backing, reading: .relativeToSurroundings(isTextWhite: shading.isTextWhite),
                remaps: Array(repeating: MenuBarShading.remapOverWallpaper, count: rowCount))
        }
    }
}

// MARK: - Colors

extension ScreenOverlay {
    /// Draws the contrast layer in the colors, and fills the strip and the bottom edge with the
    /// background color. The corners stay black.
    private func drawInColors() {
        remapView?.palette = colors.palette(in: colorSpace)
        let background = colors.background.nsColor
        strip.backgroundColor = background
        bottomEdgeCover?.layer?.backgroundColor = background.cgColor
    }
}

// MARK: - Making the windows

extension ScreenOverlay {
    private static func makeStrip(for screen: NSScreen) -> NSWindow {
        let strip = makeOverlayWindow(frame: screen.menuBarFrame, level: stripLevel)
        strip.isOpaque = true
        // AppKit posts `NSWindow.didChangeScreenProfileNotification` only for windows that ask
        // for it. `MenuBarOverlay` rebuilds the overlays on it, as the palette is in the screen's
        // color space, so every screen's strip asks.
        strip.displaysWhenScreenProfileChanges = true
        return strip
    }

    /// The backing shows and hides through its view, as the contrast layer does: the screen shows
    /// those changes on the next frame, and changes to the window itself at once.
    private static func makeBacking(for screen: NSScreen, shading: MenuBarShading) -> NSWindow {
        let window = makeOverlayWindow(frame: screen.menuBarFrame, level: backingLevel)
        window.backgroundColor = .clear
        window.isOpaque = false
        let view = NSView(frame: CGRect(origin: .zero, size: screen.menuBarFrame.size))
        view.wantsLayer = true
        view.layer?.backgroundColor = color(shading.backing)
        window.contentView = view
        return window
    }

    /// Left out on a desktop when the menu bar hides automatically: app windows then reach the top
    /// of the screen, and the remap would change their colors. The Space of a full-screen app
    /// always gets one, hidden until the menu bar is pulled down, whatever the screen reports
    /// about its menu bar while the app hides it.
    ///
    /// The layer has one row per point of the menu bar's height, each remapped for the grey macOS
    /// draws in that row.
    private static func makeContrastLayer(for screen: NSScreen, kind: SpaceKind, shading: MenuBarShading) -> NSWindow? {
        guard kind == .fullScreen || screen.reservesSpaceForMenuBar else { return nil }

        let window = makeOverlayWindow(frame: screen.menuBarFrame, level: contrastLevel)
        window.backgroundColor = .clear
        window.isOpaque = false
        let rowCount = max(Int(screen.menuBarFrame.height.rounded()), 1)
        let remapView = ColorRemapView(remaps: shading.remaps(rowCount: rowCount))
        window.contentView = remapView
        return window
    }

    /// A window right below the menu bar draws its dark border into the menu bar's last pixel
    /// row. The remap for a light menu bar would turn that border into a line in the text color,
    /// so this edge in the background color covers it.
    private static func addBottomEdgeCover(to contrastLayer: NSWindow) -> NSView {
        let cover = NSView(frame: CGRect(x: 0, y: 0, width: contrastLayer.frame.width, height: 1))
        cover.autoresizingMask = [.width]
        cover.wantsLayer = true
        contrastLayer.contentView?.addSubview(cover)
        return cover
    }

    private static func makeCorners(for screen: NSScreen, radius: CGFloat) -> [NSWindow] {
        guard radius > 0 else { return [] }

        return ScreenCorner.allCases.map { corner in
            let frame = corner.frame(
                screenFrame: screen.frame, menuBarHeight: screen.menuBarFrame.height, radius: radius
            )
            let window = makeOverlayWindow(frame: frame, level: cornerLevel)
            window.backgroundColor = .clear
            window.isOpaque = false
            window.contentView = CornerView(corner: corner, radius: radius)
            return window
        }
    }

    /// A borderless window that clicks pass through. It stays on the Space where it appears (see
    /// `updateBehavior`). It appears and disappears at once, without the fade
    /// macOS may give new windows.
    private static func makeOverlayWindow(frame: CGRect, level: NSWindow.Level) -> NSWindow {
        let window = OverlayWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.level = level
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = inactiveSpaceBehavior
        return window
    }
}

/// A window that stays where Nightbar puts it. macOS moves an ordinary window below the menu
/// bar level out from under the menu bar, and the backing must sit right there.
private final class OverlayWindow: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to _: NSScreen?) -> NSRect {
        frameRect
    }
}
