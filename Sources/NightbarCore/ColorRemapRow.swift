/// One row of the contrast layer (`ColorRemapView`) worked out in numbers: what lies behind it,
/// read with a `ColorRemapView.Reading`, remapped by the row's `ColorRemap` and drawn in a
/// `ColorRemap.Palette`. It applies the same color matrices the view installs, in the same order,
/// so tests can check the color the screen shows.
///
/// The blur is Core Animation's, so `shown(_:surroundings:)` takes the blurred surroundings as
/// given. Core Animation blurs the copy rather than what lies behind, but the copy only turns
/// colors into greys in a straight line that stays between 0 and 1, so blurring first comes out
/// the same. Like the rest of Nightbar, this takes Core Animation to filter colors as they are
/// stored in the screen's color space, to keep each filter's result between 0 and 1, and to blend
/// by color dodge as the PDF and CSS blend modes define it; it cannot look inside the private
/// filters to check. It works with exact numbers, where the screen may round between the steps.
struct ColorRemapRow {
    private let reading: ColorRemapView.Reading
    /// The matrices of the copy, the surroundings and the row, built once rather than per point.
    private let copyMatrix: [Float]
    private let surroundingsMatrix: [Float]
    private let rowMatrix: [Float]

    init(reading: ColorRemapView.Reading, remap: ColorRemap, palette: ColorRemap.Palette) {
        self.reading = reading
        copyMatrix = reading.copyBrightness.greyMatrix
        surroundingsMatrix = ColorRemapView.Reading.surroundingsBrightness.greyMatrix
        rowMatrix = remap.matrix(drawingIn: palette)
    }

    /// The color the row shows where `color` lies behind it. `surroundings` is the color of the
    /// blurred surroundings of that point; reading as is leaves it out.
    func shown(_ color: SIMD3<Float>, surroundings: SIMD3<Float>) -> SIMD3<Float> {
        ColorRemap.filter(read(color, surroundings: surroundings), through: rowMatrix)
    }

    /// What the row captures where `color` lies behind it: the color itself when reading as is,
    /// otherwise the copy, with the surroundings over it blended by color dodge.
    private func read(_ color: SIMD3<Float>, surroundings: SIMD3<Float>) -> SIMD3<Float> {
        guard reading != .asIs else { return color }
        let copy = ColorRemap.filter(color, through: copyMatrix)
        let blurredCopy = ColorRemap.filter(surroundings, through: copyMatrix)
        let surroundingsLayer = ColorRemap.filter(blurredCopy, through: surroundingsMatrix)
        return SIMD3(
            Self.colorDodge(copy.x, by: surroundingsLayer.x),
            Self.colorDodge(copy.y, by: surroundingsLayer.y),
            Self.colorDodge(copy.z, by: surroundingsLayer.z))
    }

    /// `below` divided by 1 minus `layer`, at most 1: black stays black, and a white layer turns
    /// everything else white.
    private static func colorDodge(_ below: Float, by layer: Float) -> Float {
        guard below > 0 else { return 0 }
        guard layer < 1 else { return 1 }
        return min(below / (1 - layer), 1)
    }
}
