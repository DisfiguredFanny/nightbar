import AppKit

/// The windows of one screen overlay (see `ScreenOverlay`), as `OverlayLook` changes them: one
/// change at a time, in the order it makes them.
@MainActor
protocol OverlaySurface {
    /// Makes `change` to the windows. The screen shows it with the next frame.
    func apply(_ change: OverlayLook.Change)
}

/// Waits for the screen of a screen overlay to show what changed before, so the next step of a
/// look switch never lands in the same frame (see `OverlayLook`).
@MainActor
protocol FrameWaiting {
    /// Returns once the screen has shown the changes made before, or after a short time at most.
    func waitForScreen() async
}

/// Decides what one screen overlay draws and brings its windows there (see `ScreenOverlay`).
///
/// It is told the shading macOS draws the menu bar in, the user's colors, whether macOS has pulled
/// the menu bar down over a full-screen app, and whether an app in full screen covers the screen.
/// From those and the kind of Space follow the look of the backing and the contrast layer (see
/// `ScreenOverlay.Look`), the contrast layer's palette, the background color of the strip and the
/// bottom edge, and whether the corners hide. When it is made, and whenever it is told something
/// new, it compares all of that with what the windows draw and changes only what differs: the
/// colors and the corners at once, the look in steps (see `switchLook(to:)`).
///
/// It changes the windows only through an `OverlaySurface` and waits for the screen only through a
/// `FrameWaiting`, so tests can stand in for both.
@MainActor
final class OverlayLook {
    /// A change to one of the windows of a screen overlay.
    enum Change: Equatable {
        /// The contrast layer remaps its rows, from top to bottom.
        case contrastRemaps([ColorRemap])
        /// The contrast layer reads the menu bar so before it remaps it.
        case contrastReading(ColorRemapView.Reading)
        /// The contrast layer draws black and white in the palette.
        case contrastPalette(ColorRemap.Palette)
        case contrastLayerHidden(Bool)
        /// The backing takes this grey, from 0 (black) to 1 (white).
        case backingGrey(Float)
        case backingHidden(Bool)
        /// The strip and the contrast layer's bottom edge take the background color.
        case background(SRGBColor)
        case cornersHidden(Bool)
    }

    /// What the windows draw: the look, the colors and whether the corners hide.
    private struct Drawing: Equatable {
        /// The look of the backing and the contrast layer; nil while they hide.
        let look: ScreenOverlay.Look?
        let colors: MenuBarColors
        let areCornersHidden: Bool
    }

    /// The kind of Space the windows are on.
    private let kind: SpaceKind
    /// How many rows the contrast layer has, or nil on a screen without one, which has no look.
    private let contrastRowCount: Int?
    /// The color space of the screen, which the contrast layer's palette is in.
    private let colorSpace: NSColorSpace
    private let surface: any OverlaySurface
    private let frames: any FrameWaiting
    private var shading: MenuBarShading
    private var colors: MenuBarColors
    /// Whether macOS has pulled the menu bar down over a full-screen app.
    private var isMenuBarRevealed = false
    /// Whether an app in full screen covers the screen, as VLC does on a desktop.
    private var isCoveredByFullScreenApp = false
    /// What the windows draw, or switch to now; nil until they first draw.
    private var drawing: Drawing?
    private var lookSwitch: Task<Void, Never>?

    /// Draws the windows at once for `shading` and `colors`, before they show.
    init(
        kind: SpaceKind, contrastRowCount: Int?, shading: MenuBarShading, colors: MenuBarColors,
        colorSpace: NSColorSpace, surface: any OverlaySurface, frames: any FrameWaiting
    ) {
        self.kind = kind
        self.contrastRowCount = contrastRowCount
        self.shading = shading
        self.colors = colors
        self.colorSpace = colorSpace
        self.surface = surface
        self.frames = frames
        reconcile()
    }

    /// Whether the screen shows an app in full screen, on a Space of its own or on a desktop.
    private var showsFullScreenApp: Bool {
        kind == .fullScreen || isCoveredByFullScreenApp
    }

    /// The look the menu bar needs now (see `ScreenOverlay.Look.needed`). Nil on a screen without a
    /// contrast layer.
    private var neededLook: ScreenOverlay.Look? {
        guard let contrastRowCount else { return nil }
        return ScreenOverlay.Look.needed(
            showsFullScreenApp: showsFullScreenApp, isRevealed: isMenuBarRevealed, shading: shading,
            rowCount: contrastRowCount)
    }

    /// What the windows need to draw now. The corners hide while an app in full screen covers
    /// the screen: they would cover the top of the app.
    private var neededDrawing: Drawing {
        Drawing(look: neededLook, colors: colors, areCornersHidden: isCoveredByFullScreenApp)
    }

    /// Remaps the contrast layer, and changes the backing, for the greys macOS now draws the menu
    /// bar in, in steps (see `switchLook(to:)`).
    func setShading(_ shading: MenuBarShading) {
        self.shading = shading
        reconcile()
    }

    /// Draws the menu bar in `colors`. They change the contrast layer's palette but not the
    /// backing, so they need no steps and take effect at once.
    func setColors(_ colors: MenuBarColors) {
        self.colors = colors
        reconcile()
    }

    /// Shows the backing and the contrast layer over a full-screen app while macOS pulls the menu
    /// bar down over it, remapped for the wallpaper macOS paints behind the menu bar, and hides them
    /// once it slid away.
    func setMenuBarRevealed(_ isRevealed: Bool) {
        isMenuBarRevealed = isRevealed
        reconcile()
    }

    /// Hides the corners while an app in full screen covers the screen, and the backing and the
    /// contrast layer too unless the menu bar is pulled down: they would cover the top of the app.
    func setCoveredByFullScreenApp(_ isCovered: Bool) {
        isCoveredByFullScreenApp = isCovered
        reconcile()
    }

    /// Stops a look switch still running, as the windows close.
    func stopSwitching() {
        lookSwitch?.cancel()
    }

    /// Brings the windows to what they need to draw now. The first time, before they show, it
    /// draws everything at once. After that it changes only what differs: the colors and the
    /// corners at once, and the look in steps, unless the backing and the contrast layer show or
    /// switch to it already.
    private func reconcile() {
        let needed = neededDrawing
        defer { self.drawing = needed }
        guard let drawn = drawing else {
            drawAtOnce(needed)
            return
        }
        if needed.colors != drawn.colors {
            drawInColors(needed.colors)
        }
        if needed.areCornersHidden != drawn.areCornersHidden {
            surface.apply(.cornersHidden(needed.areCornersHidden))
        }
        if needed.look != drawn.look {
            startSwitch(to: needed.look)
        }
    }

    private func drawAtOnce(_ drawing: Drawing) {
        if contrastRowCount != nil {
            let look = drawing.look
            if let look {
                surface.apply(.backingGrey(look.backing))
                surface.apply(.contrastReading(look.reading))
                surface.apply(.contrastRemaps(look.remaps))
            }
            surface.apply(.backingHidden(look == nil))
            surface.apply(.contrastLayerHidden(look == nil))
        }
        drawInColors(drawing.colors)
        surface.apply(.cornersHidden(drawing.areCornersHidden))
    }

    /// Draws the contrast layer in the colors, and fills the strip and the bottom edge with the
    /// background color. The corners stay black.
    private func drawInColors(_ colors: MenuBarColors) {
        if contrastRowCount != nil {
            surface.apply(.contrastPalette(colors.palette(in: colorSpace)))
        }
        surface.apply(.background(colors.background))
    }
}

// MARK: - Switching the look

extension OverlayLook {
    /// Starts switching to `look`. A new switch takes over from one still running.
    private func startSwitch(to look: ScreenOverlay.Look?) {
        lookSwitch?.cancel()
        lookSwitch = Task { [weak self] in await self?.switchLook(to: look) }
    }

    /// Switches the backing and the contrast layer to `look`, or hides them when it is nil, in
    /// steps the screen shows one after the other: first the contrast layer turns everything
    /// black, drawn in the background color, then the backing changes below it, then the
    /// contrast layer takes its new remaps or hides. Every step changes one window, so the screen
    /// never shows them out of step. A switch that a new one replaced before it started does
    /// nothing.
    private func switchLook(to look: ScreenOverlay.Look?) async {
        guard !Task.isCancelled, let contrastRowCount else { return }
        surface.apply(.contrastRemaps(Array(repeating: .black, count: contrastRowCount)))
        surface.apply(.contrastLayerHidden(false))
        guard await waitForScreen() else { return }

        if let look {
            surface.apply(.backingGrey(look.backing))
        }
        surface.apply(.backingHidden(look == nil))
        guard await waitForScreen() else { return }

        if let look {
            surface.apply(.contrastReading(look.reading))
            surface.apply(.contrastRemaps(look.remaps))
        } else {
            surface.apply(.contrastLayerHidden(true))
        }
    }

    /// Waits for the screen to show the step before. False when a new switch took over meanwhile.
    private func waitForScreen() async -> Bool {
        await frames.waitForScreen()
        return !Task.isCancelled
    }
}
