/// Changes every colour channel of the menu bar to `gain × value + offset`, kept between 0 and 1.
///
/// On a light wallpaper macOS draws black text, and windows cannot change that. So Nightbar puts a
/// white backing under the menu bar and redraws it through this remap: the backing becomes black
/// and the text white (see `MenuBarShading`).
struct ColorRemap: Equatable {
    /// What the remap reads as the value of a pixel.
    enum Input: Equatable {
        /// Each colour channel on its own, so greys stay grey and colours keep their hue.
        case eachChannel
        /// How bright the pixel looks, the same for all three channels, so every colour turns grey.
        case luminance
    }

    /// How much red, green and blue add to how bright a pixel looks (Rec. 709).
    static let luminanceWeights: [Float] = [0.2126, 0.7152, 0.0722]

    /// Turns every colour black, to hide what lies below for a moment.
    static let black = Self(gain: 0, offset: 0)

    let gain: Float
    let offset: Float
    let input: Input

    init(gain: Float, offset: Float, input: Input = .eachChannel) {
        self.gain = gain
        self.offset = offset
        self.input = input
    }

    /// The new value of a grey from 0 to 1, or for a `.luminance` remap of a pixel as bright as
    /// `value`. Both inputs read a grey the same, but a colour only gets the remap the contrast
    /// layer gives it through `matrix`.
    func apply(_ value: Float) -> Float {
        min(max(gain * value + offset, 0), 1)
    }

    /// The remap as a 4 × 5 colour matrix, row by row: red, green, blue, alpha. Alpha stays as is.
    var matrix: [Float] {
        let colourRows: [Float] = (0..<3).flatMap { channel -> [Float] in
            let weights: [Float] = inputWeights(forChannel: channel).map { gain * $0 }
            return weights + [0, offset]
        }
        return colourRows + [0, 0, 0, 1, 0]
    }

    /// How much red, green and blue make up the value the remap reads for one output channel.
    private func inputWeights(forChannel channel: Int) -> [Float] {
        switch input {
        case .eachChannel: (0..<3).map { $0 == channel ? Float(1) : Float(0) }
        case .luminance: Self.luminanceWeights
        }
    }
}

extension ColorRemap {
    /// How far from the background, as a share of the way to the foreground, a value still turns
    /// black. A background a little off the one Nightbar expects then still looks black instead
    /// of dark grey.
    static let backgroundTolerance: Float = 0.05

    /// Turns `background` black and `foreground` white, and every value between them into the
    /// matching grey, without cutting any off.
    ///
    /// macOS draws the faint parts of icons, such as missing Wi-Fi bars, quiet speaker waves or
    /// the empty part of the battery, as the foreground at part strength over the background. A
    /// part drawn at 30 % of the way from the background to the foreground comes out at 30 %
    /// white, so it looks the same as macOS would draw it in white on black. Values within
    /// `backgroundTolerance` of the background turn black.
    init(background: Float, foreground: Float, input: Input = .eachChannel) {
        let black = background + Self.backgroundTolerance * (foreground - background)
        let gain = 1 / (foreground - black)
        self.init(gain: gain, offset: -black * gain, input: input)
    }
}
