/// Changes every colour channel of the menu bar to `gain × value + offset`, kept between 0 and 1.
///
/// On a light wallpaper macOS draws black text, and windows cannot change that. So Nightbar puts a
/// white backing under the menu bar and redraws it through this remap: the backing becomes black
/// and the text white (see `MenuBarShading`).
struct ColorRemap: Equatable {
    /// Turns every colour black, to hide what lies below for a moment.
    static let black = Self(gain: 0, offset: 0)
    /// Turns black white and white black.
    static let inverse = Self(gain: -1, offset: 1)
    /// Leaves every colour as it is.
    static let unchanged = Self(gain: 1, offset: 0)
    /// How much red, green and blue add to how bright a colour looks (Rec. 709). They add up to 1.
    static let luminanceWeights: [Float] = [0.2126, 0.7152, 0.0722]

    let gain: Float
    let offset: Float

    /// The new value of a colour channel from 0 to 1.
    func apply(_ value: Float) -> Float {
        min(max(gain * value + offset, 0), 1)
    }

    /// The remap as a 4 × 5 colour matrix, row by row: red, green, blue, alpha. Each colour channel
    /// is remapped on its own, so greys stay grey and colours keep their hue. Alpha stays as is.
    var matrix: [Float] {
        let colourRows: [Float] = (0..<3).flatMap { channel -> [Float] in
            (0..<3).map { $0 == channel ? gain : 0 } + [0, offset]
        }
        return colourRows + [0, 0, 0, 1, 0]
    }

    /// The remap applied to how bright each colour looks, as a 4 × 5 colour matrix like `matrix`:
    /// every colour turns grey. Alpha stays as is.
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
        self.init(gain: gain, offset: -black * gain)
    }
}
