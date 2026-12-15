/// Changes every colour channel of the menu bar to `gain × value + offset`, kept between 0 and 1.
///
/// On a light wallpaper macOS draws black text, and windows cannot change that. So Nightbar puts a
/// white backing under the menu bar and redraws it through this remap: the backing becomes black
/// and the text white (see `MenuBarShading`).
struct ColorRemap: Equatable {
    /// The colours a remap draws black and white in, as red, green and blue from 0 to 1 in the
    /// screen's colour space.
    struct Palette: Equatable {
        /// Black as itself and white as itself.
        static let blackAndWhite = Self(background: .zero, text: .one)

        let background: SIMD3<Float>
        let text: SIMD3<Float>
    }

    /// Turns every colour black, drawn in the palette's background, to hide what lies below for a
    /// moment.
    static let black = Self(gain: 0, offset: 0)
    /// Turns black white and white black.
    static let inverse = Self(gain: -1, offset: 1)
    /// Leaves every colour as it is.
    static let unchanged = Self(gain: 1, offset: 0)
    /// How much red, green and blue add to how bright a colour looks (Rec. 709). They add up to 1.
    static let luminanceWeights: [Float] = [0.2126, 0.7152, 0.0722]

    /// How much a value near the black end may differ from it and still turn black, as a share
    /// of the way to white (see `init(background:foreground:tolerance:)`).
    let tolerance: Float
    let gain: Float
    let offset: Float

    init(gain: Float, offset: Float, tolerance: Float = 0) {
        self.gain = gain
        self.offset = offset
        self.tolerance = tolerance
    }

    /// The same remap without a tolerance: it turns exactly the values black that the tolerance
    /// was measured from, and values beyond them stay above black rather than reaching it.
    private var withoutTolerance: Self {
        Self(gain: gain * (1 - tolerance), offset: offset * (1 - tolerance) + tolerance)
    }

    /// The new value of a colour channel from 0 to 1.
    func apply(_ value: Float) -> Float {
        min(max(gain * value + offset, 0), 1)
    }

    /// The remap as a 4 × 5 colour matrix, row by row: red, green, blue, alpha. Each colour channel
    /// is remapped on its own, so greys stay grey and colours keep their hue, and then drawn in
    /// `palette`: what the remap turns black takes its background, what it turns white its text,
    /// and every grey between them the matching mix. Alpha stays as is.
    ///
    /// Core Animation keeps only the result between 0 and 1, not the remap on its way there, so
    /// the tolerance holds only in a channel where the background is 0 and the text above it, or
    /// the background 1 and the text below it: values past the background come out beyond it,
    /// and Core Animation brings them back. In any other channel they would come out past the
    /// background colour, so it drops the tolerance and draws the background exactly; a value a
    /// little off it then shows a little towards the text colour.
    func matrix(drawingIn palette: Palette) -> [Float] {
        let colourRows: [Float] = (0..<3).flatMap { channel -> [Float] in
            let background = palette.background[channel]
            let span = palette.text[channel] - background
            let remap = Self.keepsBackgroundInRange(background, span: span) ? self : withoutTolerance
            return (0..<3).map { $0 == channel ? remap.gain * span : 0 } + [0, background + remap.offset * span]
        }
        return colourRows + [0, 0, 0, 1, 0]
    }

    /// Whether Core Animation brings a value past `background`, away from the text, back to it.
    private static func keepsBackgroundInRange(_ background: Float, span: Float) -> Bool {
        let roundingError: Float = 0.00001
        return (background < roundingError && span > 0) || (background > 1 - roundingError && span < 0)
    }

    /// The remap applied to how bright each colour looks, as a 4 × 5 colour matrix like
    /// `matrix(drawingIn:)` in black and white: every colour turns grey. Alpha stays as is.
    var greyMatrix: [Float] {
        let colourRow = Self.luminanceWeights.map { gain * $0 } + [0, offset]
        return colourRow + colourRow + colourRow + [0, 0, 0, 1, 0]
    }
}

extension ColorRemap {
    /// How far from the background, as a share of the way to the foreground, a value still turns
    /// black. A background a little off the one Nightbar expects then still looks black instead
    /// of dark grey.
    static let backgroundTolerance: Float = 0.05

    /// Turns `background` black and `foreground` white, and every value between them into the
    /// matching grey, without cutting any off. Values within `tolerance` of the background, as a
    /// share of the way to the foreground, turn black too.
    ///
    /// macOS draws the faint parts of icons, such as missing Wi-Fi bars, quiet speaker waves or
    /// the empty part of the battery, as the foreground at part strength over the background. A
    /// part drawn at 30 % of the way from the background to the foreground comes out at 30 %
    /// white, so it looks the same as macOS would draw it in white on black. Values within
    /// `backgroundTolerance` of the background turn black.
    init(background: Float, foreground: Float, tolerance: Float = backgroundTolerance) {
        let black = background + tolerance * (foreground - background)
        let gain = 1 / (foreground - black)
        self.init(gain: gain, offset: -black * gain, tolerance: tolerance)
    }
}
