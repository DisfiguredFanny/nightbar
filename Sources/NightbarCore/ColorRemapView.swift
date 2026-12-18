import AppKit
import QuartzCore

/// Shows whatever lies behind its window, split into equal rows from top to bottom, each with its
/// own `ColorRemap` applied, read as it is or relative to its surroundings (see `Reading`), and
/// drawn in one `ColorRemap.Palette`. `ColorRemapRow` works out the color a row shows at one point,
/// from the same matrices.
///
/// AppKit has no public way to filter what lies behind a window. This view uses Core Animation's
/// private backdrop layer and color matrix filter, the same parts macOS uses for its own blur
/// and vibrancy. If a future macOS removes them, the view stays empty and the menu bar looks as
/// macOS draws it.
final class ColorRemapView: NSView {
    /// How the view reads what lies behind its window before the rows remap it.
    enum Reading: Equatable {
        /// As it is.
        case asIs
        /// How bright each point looks divided by how bright its blurred surroundings look, as
        /// grey, so a background of any brightness and color reads as white, and whatever is drawn
        /// as a share of it reads as that share. Colorful detail in the background then leaves
        /// grey at most, never its own color. With white text, what lies behind is inverted first,
        /// so the background still reads as white and the text as black.
        case relativeToSurroundings(isTextWhite: Bool)

        /// What the surroundings show: how bright the blurred copy looks, inverted, so the color
        /// dodge blend mode divides the copy by how bright its surroundings look.
        static let surroundingsBrightness = ColorRemap.inverse

        /// What the copy shows: how bright what lies behind looks, inverted for white text. Reading
        /// as is, the copy hides.
        var copyBrightness: ColorRemap {
            self == .relativeToSurroundings(isTextWhite: true) ? .inverse : .unchanged
        }
    }

    /// The backdrop layers of the rows share what they capture, so the window server captures the
    /// menu bar once rather than once per row.
    private static let backdropGroupName = "app.nightbar.menu-bar"
    /// How far around each point the surroundings reach, in points: past the width of a menu bar
    /// icon, so the icon hardly darkens its own surroundings, and close enough to follow a
    /// wallpaper whose colors change across the screen.
    private static let surroundingsRadius = 40

    /// One remap per row, from top to bottom.
    var remaps: [ColorRemap] {
        didSet { applyRemaps() }
    }

    /// The colors every row draws black and white in.
    var palette = ColorRemap.Palette.blackAndWhite {
        didSet { applyRemaps() }
    }

    var reading = Reading.asIs {
        didSet { applyReading() }
    }

    /// One backdrop layer per row, from top to bottom.
    private var rows: [CALayer] = []

    /// Below the rows: a copy of what lies behind, and its surroundings, which divide the copy.
    /// Shown only while reading relative to the surroundings. Empty when Core Animation lacks the
    /// parts.
    private let surroundingsLayers: [CALayer]

    init(remaps: [ColorRemap]) {
        self.remaps = remaps
        surroundingsLayers = Self.makeSurroundingsLayers() ?? []
        super.init(frame: .zero)
        wantsLayer = true
        for (index, layer) in surroundingsLayers.enumerated() {
            self.layer?.insertSublayer(layer, at: UInt32(index))
        }
        applyRemaps()
        applyReading()
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layOutRows()
        CATransaction.commit()
    }

    /// Swaps the filters at once. Core Animation would otherwise fade from the old colors to the new ones.
    private func applyRemaps() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if rows.count != remaps.count {
            replaceRows()
        }
        for (row, remap) in zip(rows, remaps) {
            row.filters = Self.makeColorMatrixFilter(remap.matrix(drawingIn: palette)).map { [$0] }
        }
        CATransaction.commit()
    }

    /// Makes one backdrop layer per remap, below the view's subviews.
    private func replaceRows() {
        for row in rows {
            row.removeFromSuperlayer()
        }
        rows = remaps.compactMap { _ in Self.makeBackdropLayer(groupName: Self.backdropGroupName) }
        for (index, row) in rows.enumerated() {
            layer?.insertSublayer(row, at: UInt32(surroundingsLayers.count + index))
        }
        layOutRows()
    }

    /// Shows the copy and its surroundings while reading relative to the surroundings, at once.
    /// The copy shows how bright what lies behind looks, inverted for white text.
    private func applyReading() {
        guard let copy = surroundingsLayers.first else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in surroundingsLayers {
            layer.isHidden = reading == .asIs
        }
        copy.filters = Self.makeColorMatrixFilter(reading.copyBrightness.greyMatrix).map { [$0] }
        CATransaction.commit()
    }

    /// Stacks the rows from the top of the view down, and spreads the copy and its surroundings
    /// over the whole view. Layers count y from the bottom.
    private func layOutRows() {
        for layer in surroundingsLayers {
            layer.frame = bounds
        }
        guard !rows.isEmpty else { return }
        let rowHeight = bounds.height / CGFloat(rows.count)
        for (index, row) in rows.enumerated() {
            let top = bounds.maxY - CGFloat(index) * rowHeight
            row.frame = CGRect(x: bounds.minX, y: top - rowHeight, width: bounds.width, height: rowHeight)
        }
    }

    /// A layer that shows what lies behind it, including other apps' windows and the layers below
    /// it in this view. Layers that share `groupName` share what they capture.
    private static func makeBackdropLayer(groupName: String) -> CALayer? {
        guard let backdropClass = NSClassFromString("CABackdropLayer") as? CALayer.Type else { return nil }
        let backdrop = backdropClass.init()
        backdrop.setValue(true, forKey: "windowServerAware")
        backdrop.setValue(groupName, forKey: "groupName")
        return backdrop
    }

    /// A copy of what lies behind, and above it how bright its blurred surroundings look,
    /// inverted (see `Reading.surroundingsBrightness`). The color dodge blend mode divides what
    /// lies below a layer by 1 minus the layer, so the surroundings divide the copy.
    private static func makeSurroundingsLayers() -> [CALayer]? {
        guard
            let copy = makeBackdropLayer(groupName: "\(backdropGroupName).copy"),
            let surroundings = makeBackdropLayer(groupName: "\(backdropGroupName).surroundings"),
            let blur = makeFilter("gaussianBlur"),
            let invertedBrightness = makeColorMatrixFilter(Reading.surroundingsBrightness.greyMatrix),
            let colorDodge = makeFilter("colorDodgeBlendMode")
        else { return nil }

        blur.setValue(surroundingsRadius, forKey: "inputRadius")
        // Without it the blur fades towards the edges, which lie close by in a menu bar.
        blur.setValue(true, forKey: "inputNormalizeEdges")
        surroundings.filters = [blur, invertedBrightness]
        surroundings.compositingFilter = colorDodge
        return [copy, surroundings]
    }

    private static func makeColorMatrixFilter(_ matrix: [Float]) -> NSObject? {
        guard let filter = makeFilter("colorMatrix") else { return nil }
        var values = matrix
        let colorMatrix = NSValue(bytes: &values, objCType: "{CAColorMatrix=ffffffffffffffffffff}")
        filter.setValue(colorMatrix, forKey: "inputColorMatrix")
        return filter
    }

    private static func makeFilter(_ type: String) -> NSObject? {
        let makeFilter = NSSelectorFromString("filterWithType:")
        guard
            let filterClass = NSClassFromString("CAFilter") as? NSObject.Type,
            filterClass.responds(to: makeFilter)
        else { return nil }
        return filterClass.perform(makeFilter, with: type)?.takeUnretainedValue() as? NSObject
    }
}
