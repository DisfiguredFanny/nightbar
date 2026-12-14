/// The greys macOS draws the menu bar in over Nightbar's black strip: its background, which may
/// change from the top row to the bottom one, and its text and icons.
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

    /// White text over the black strip, measured with the strip behind the menu bar. macOS lays
    /// no grey over the strip under a dark menu bar.
    static let darkMenuBar = Self(topBackground: 0, bottomBackground: 0, foreground: 0.9)

    /// Black text over the grey gradient macOS lays over the strip on a light wallpaper. The grey
    /// measured about 0.45 at the top, 0.37 in the middle and 0.29 at the bottom.
    static let lightMenuBar = Self(topBackground: 0.45, bottomBackground: 0.29, foreground: 0)

    /// The solid grey macOS paints the menu bar in, with white text, when Reduce Transparency is
    /// on in dark mode. It hides the black strip, so the grey needs remapping too. The grey
    /// measured 0.125 from top to bottom.
    static let reducedTransparencyDarkMenuBar = Self(topBackground: 0.125, bottomBackground: 0.125, foreground: 1)

    /// The solid light grey macOS paints the menu bar in, with black text, when Reduce
    /// Transparency is on in light mode. The grey measured 0.855 from top to bottom.
    static let reducedTransparencyLightMenuBar = Self(topBackground: 0.855, bottomBackground: 0.855, foreground: 0)

    /// How bright the wallpaper may be behind white text when macOS pulls the menu bar down over a
    /// full-screen app. The brightest parts of a dark wallpaper measured about 0.7, the text 0.95 to 1.
    static let brightestWallpaperBehindWhiteText: Float = 0.7

    /// How dark the wallpaper may be behind black text when macOS pulls the menu bar down over a
    /// full-screen app: the mirror image of `brightestWallpaperBehindWhiteText`.
    static let darkestWallpaperBehindBlackText: Float = 0.3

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

    /// The remap for the menu bar while macOS pulls it down over a full-screen app. macOS then
    /// paints a slice of the wallpaper behind it, in any colour, so a remap per channel would
    /// keep the colours. This one reads how bright each pixel is instead: everything up to the
    /// wallpaper's brightness turns black and the text turns white. Faint parts of icons, which
    /// lie between the two, come out fainter or vanish.
    var remapOverWallpaper: ColorRemap {
        let isTextWhite = foreground > 0.5
        return isTextWhite
            ? ColorRemap(background: Self.brightestWallpaperBehindWhiteText, foreground: 1, input: .luminance)
            : ColorRemap(background: Self.darkestWallpaperBehindBlackText, foreground: 0, input: .luminance)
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
