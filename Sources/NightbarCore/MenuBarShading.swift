/// The greys macOS draws the menu bar in over Nightbar's backing (see `ScreenOverlay`): its
/// background, which may change from the top row to the bottom one, and its text and icons.
///
/// Nightbar remaps each row of the menu bar so its background turns black and its text white
/// (see `ColorRemap`). Icons keep their faint parts, because every grey between background and
/// text turns into the matching grey between black and white.
struct MenuBarShading: Equatable {
    /// The background in the top row of the menu bar, from 0 (black) to 1 (white).
    let topBackground: Float
    /// The background in the bottom row. macOS fades straight from the top one to this one.
    let bottomBackground: Float
    /// Text and the solid parts of icons.
    let foreground: Float

    /// White text over the black backing.
    static let darkMenuBar = Self(topBackground: 0, bottomBackground: 0, foreground: 0.9)

    /// Black text over the white backing. macOS lays its grey gradient for a light wallpaper below
    /// the backing, so the menu bar shows the backing exactly white.
    static let lightMenuBar = Self(topBackground: 1, bottomBackground: 1, foreground: 0)

    /// The solid grey macOS paints the menu bar in, with white text, when Reduce Transparency is
    /// on in dark mode. It hides the backing, so the grey needs remapping too. The grey
    /// measured 0.125 from top to bottom.
    static let reducedTransparencyDarkMenuBar = Self(topBackground: 0.125, bottomBackground: 0.125, foreground: 1)

    /// The solid light grey macOS paints the menu bar in, with black text, when Reduce
    /// Transparency is on in light mode. The grey measured 0.855 from top to bottom.
    static let reducedTransparencyLightMenuBar = Self(topBackground: 0.855, bottomBackground: 0.855, foreground: 0)

    /// The remap for the menu bar while macOS pulls it down over a full-screen app. macOS then
    /// paints a slice of the wallpaper behind it, in any colour and brightness, and draws text and
    /// icons as a share of it: the icons measured 0.149 of the white backing and 0.132 of a
    /// wallpaper at 0.896. So the contrast layer reads the menu bar relative to its surroundings
    /// (see `ColorRemapView.Reading`), where the wallpaper reads as white and every share of it as
    /// it would over the backing. This remap turns it all as it does over the backing, except
    /// that everything within `wallpaperTolerance` of the wallpaper turns black too.
    static let remapOverWallpaper = ColorRemap(background: 1, foreground: 0, tolerance: wallpaperTolerance)

    /// How much darker than its surroundings, read relative to them, a point of the wallpaper
    /// behind a pulled-down menu bar may be and still turn black. A wallpaper with fine detail,
    /// such as a photo of a forest, has spots up to about that much darker or lighter than the
    /// blur around them, which would otherwise show through as grey. It costs faint parts of
    /// icons some strength: a part drawn at 30 % comes out at about 15 %.
    static let wallpaperTolerance: Float = 0.15

    /// The shading for a dark or light menu bar, painted solid when Reduce Transparency is on.
    static func forMenuBar(isDark: Bool, isTransparencyReduced: Bool) -> Self {
        switch (isDark, isTransparencyReduced) {
        case (true, true): .reducedTransparencyDarkMenuBar
        case (true, false): .darkMenuBar
        case (false, true): .reducedTransparencyLightMenuBar
        case (false, false): .lightMenuBar
        }
    }

    /// The background at `height`, from 0 at the top of the menu bar to 1 at the bottom.
    func background(at height: Float) -> Float {
        topBackground + (bottomBackground - topBackground) * height
    }

    /// The grey of the backing: black under white text, white under black text. `remaps(rowCount:)`
    /// turns it black, and read relative to its surroundings it reads as white, which
    /// `remapOverWallpaper` turns black. So wherever a sliding menu bar does not cover yet, the
    /// backing shows black, and not the app or the strip below it, whose dark parts the remap for
    /// black text would turn white.
    var backing: Float {
        isTextWhite ? 0 : 1
    }

    /// Whether macOS draws the text white, on a dark menu bar.
    var isTextWhite: Bool {
        foreground > 0.5
    }

    /// One remap for each of `rowCount` equal rows of the menu bar, from top to bottom. Each row
    /// turns the background at its middle black.
    func remaps(rowCount: Int) -> [ColorRemap] {
        (0..<rowCount).map { row in
            let middle = (Float(row) + 0.5) / Float(rowCount)
            return ColorRemap(background: background(at: middle), foreground: foreground)
        }
    }
}
