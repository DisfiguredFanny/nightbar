import AppKit

/// The windows that black out the menu bar of one screen on one Space: a black strip behind the
/// menu bar, a contrast layer over it, and black rounded corners below it.
///
/// The strip sits just above the wallpaper, below desktop icons and windows, so the menu bar
/// looks black and the wallpaper itself stays untouched. On a light wallpaper that is not
/// enough: macOS lays a grey gradient over the strip, and it may draw black text, because it
/// picks the menu bar colours from the wallpaper and ignores windows. So a contrast layer sits
/// over the menu bar and remaps its colours to black with white text (see `MenuBarShading`).
///
/// The corners sit above windows, so the screen area below the menu bar looks like a rounded
/// rectangle even when a window fills it. They stay below menus, so menus are never cut off.
///
/// The windows belong to one Space, the active one or one given when they are made, so they
/// slide in and out with it when the user swipes between Spaces. Windows that join all Spaces
/// only move to the new Space once the swipe ends, so during it the menu bar would show its own
/// colours.
///
/// A full-screen app has macOS hide the menu bar, which slides down over the app when the pointer
/// reaches the top of the screen. macOS then paints a slice of the wallpaper behind it, which
/// hides the strip, so meanwhile the contrast layer remaps the wallpaper to black (see
/// `MenuBarRevealWatcher`). On the Space of a full-screen app, and on a desktop while an app in
/// full screen covers it, the contrast layer shows only then, and the corners never: either would
/// cover the top of the app. The strip stays behind the app there, out of sight.
@MainActor
final class ScreenOverlay {
    /// The window level of the strip: just above the wallpaper.
    ///
    /// macOS keeps a window called "underbelly" one level above the desktop icons. On a light
    /// wallpaper it lays a grey gradient over the menu bar. The strip must stay below it: above
    /// it, the bar would be black under black text, and the contrast layer would turn it all
    /// white. With the strip below, the contrast layer gets black text on grey, which it can
    /// remap to white text on black.
    static let stripLevel = NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    private static let cornerLevel = NSWindow.Level.statusBar
    /// Above the menu bar and its icons, below menus.
    static let contrastLevel = NSWindow.Level(NSWindow.Level.statusBar.rawValue + 1)

    /// How a window behaves while its Space is not shown: it slides in with the Space when the
    /// user swipes to it. A transient window would only appear once the swipe ends, and showing
    /// one would move it to the active Space.
    static let inactiveSpaceBehavior: NSWindow.CollectionBehavior = [.stationary, .ignoresCycle]
    /// How a window behaves while its Space is shown: Mission Control hides it, so it never
    /// colours or rounds the Mission Control view. A stationary window would stay on top of it.
    static let activeSpaceBehavior: NSWindow.CollectionBehavior = [.transient, .ignoresCycle]

    let displayID: CGDirectDisplayID?
    /// The kind of Space the windows were made for.
    let kind: SpaceKind
    private let strip: NSWindow
    private let contrastLayer: NSWindow?
    private let corners: [NSWindow]
    private var shading: MenuBarShading
    /// Whether macOS has pulled the menu bar down over a full-screen app.
    private var isMenuBarRevealed = false
    /// Whether an app in full screen covers the screen, as VLC does on a desktop.
    private var isCoveredByFullScreenApp = false

    /// Whether the screen shows an app in full screen, on a Space of its own or on a desktop.
    private var showsFullScreenApp: Bool {
        kind == .fullScreen || isCoveredByFullScreenApp
    }

    /// Whether the windows are on the Space their screen shows now.
    var isOnActiveSpace: Bool {
        strip.isOnActiveSpace
    }

    /// The Space the windows are on, or nil when the window server does not tell (see `Spaces`).
    var spaceID: SpaceID? {
        Spaces.spaceIDs(of: strip).first
    }

    /// The windows from bottom to top: the strip first, so the contrast layer never sits over a
    /// menu bar without its strip. That would flash for a frame.
    private var windowsInShowingOrder: [NSWindow] {
        [strip] + [contrastLayer].compactMap { $0 } + corners
    }

    /// Shows the windows on the active Space, or on `space` when given. That Space may be one the
    /// user has not visited yet.
    init(
        screen: NSScreen, kind: SpaceKind, cornerRadius: CornerRadius, shading: MenuBarShading,
        space: SpaceID? = nil
    ) {
        displayID = screen.displayID
        self.kind = kind
        self.shading = shading
        strip = Self.makeStrip(for: screen)
        contrastLayer = Self.makeContrastLayer(for: screen, kind: kind, shading: shading)
        corners = kind == .desktop ? Self.makeCorners(for: screen, radius: cornerRadius.points) : []
        updateContrastLayer()
        show(on: space)
    }

    /// Remaps the contrast layer for the menu bar's new colours.
    func setShading(_ shading: MenuBarShading) {
        self.shading = shading
        updateContrastLayer()
    }

    /// Remaps the contrast layer for the wallpaper macOS paints behind the menu bar while it is
    /// pulled down over a full-screen app, and back once it hides.
    func setMenuBarRevealed(_ isRevealed: Bool) {
        guard isRevealed != isMenuBarRevealed else { return }
        isMenuBarRevealed = isRevealed
        updateContrastLayer()
    }

    /// Hides the corners while an app in full screen covers the screen, and the contrast layer too
    /// unless the menu bar is pulled down: they would cover the top of the app.
    func setCoveredByFullScreenApp(_ isCovered: Bool) {
        guard isCovered != isCoveredByFullScreenApp else { return }
        isCoveredByFullScreenApp = isCovered
        for corner in corners {
            corner.contentView?.isHidden = isCovered
        }
        updateContrastLayer()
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
        for window in windowsInShowingOrder.reversed() {
            window.orderOut(nil)
        }
    }

    /// Puts the windows on their Space before showing them, so they never appear on the active one.
    /// They are shown stationary, so they stay on that Space, and only then get the behaviour of
    /// their Space.
    private func show(on space: SpaceID?) {
        if let space {
            Spaces.move(windowsInShowingOrder, to: space)
        }
        for window in windowsInShowingOrder {
            window.orderFrontRegardless()
        }
        updateBehavior()
    }

    /// Gives the contrast layer the remaps for what macOS draws behind the menu bar now, and
    /// hides it over a full-screen app while the menu bar is hidden. Does nothing when
    /// the screen has no contrast layer.
    private func updateContrastLayer() {
        guard let contrastLayer, let remapView = contrastLayer.contentView as? ColorRemapView else { return }
        let rowCount = remapView.remaps.count
        remapView.remaps =
            isMenuBarRevealed
            ? Array(repeating: shading.remapOverWallpaper, count: rowCount) : shading.remaps(rowCount: rowCount)
        contrastLayer.alphaValue = !showsFullScreenApp || isMenuBarRevealed ? 1 : 0
    }

    // MARK: - Making the windows

    private static func makeStrip(for screen: NSScreen) -> NSWindow {
        let strip = makeOverlayWindow(frame: screen.menuBarFrame, level: stripLevel)
        strip.backgroundColor = .black
        strip.isOpaque = true
        return strip
    }

    /// Left out on a desktop when the menu bar hides automatically: app windows then reach the top
    /// of the screen, and the remap would change their colours. The Space of a full-screen app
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
        remapView.addSubview(makeBottomEdgeCover(width: window.frame.width))
        window.contentView = remapView
        return window
    }

    /// A window right below the menu bar draws its dark border into the menu bar's last pixel
    /// row. The remap for a light menu bar would turn that border into a white line, so this
    /// black edge covers it.
    private static func makeBottomEdgeCover(width: CGFloat) -> NSView {
        let cover = NSView(frame: CGRect(x: 0, y: 0, width: width, height: 1))
        cover.autoresizingMask = [.width]
        cover.wantsLayer = true
        cover.layer?.backgroundColor = NSColor.black.cgColor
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
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.animationBehavior = .none
        window.level = level
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.collectionBehavior = inactiveSpaceBehavior
        return window
    }
}
