import CoreGraphics

/// The image the shape behind the Dock is drawn from: a rounded slab in the Dock's color, and
/// around it, where the Dock's edges are solid, the color spilling out and fading away (see
/// `DockGeometry.spillWidth`).
///
/// The image stretches along its middle row and column (`contentsCenter`), so one image fits the
/// Dock at any length, and Core Animation resizes it with the Dock.
struct DockSlab: Equatable {
    /// The corner radius of the slab itself.
    let cornerRadius: CGFloat
    /// How far the color spills out past the slab, or 0.
    let spill: CGFloat
    let color: SRGBColor
    /// Pixels per point.
    let scale: CGFloat

    /// How far the straight part of each side begins from the image's edges, in points.
    var margin: CGFloat {
        spill + cornerRadius
    }

    /// The width and height of the image, in points: the corners on each side, and one point
    /// between them to stretch.
    var size: CGFloat {
        2 * margin + 1
    }

    /// The point in the middle of the image that stretches, in the unit coordinates Core
    /// Animation takes.
    var contentsCenter: CGRect {
        CGRect(x: margin / size, y: margin / size, width: 1 / size, height: 1 / size)
    }

    /// How opaque the color is `distance` points outside the slab: fully on it and for the solid
    /// part of the spill (see `DockGeometry.solidSpillFraction`), then fading in a straight line to
    /// nothing at `spill`.
    func alpha(atDistance distance: CGFloat) -> CGFloat {
        guard distance > 0 else { return 1 }
        let solid = spill * DockGeometry.solidSpillFraction
        guard distance > solid else { return 1 }
        guard spill > solid else { return 0 }
        return max(0, (spill - distance) / (spill - solid))
    }

    /// Draws the image, or nil should the drawing fail.
    func makeImage() -> CGImage? {
        let pixels = Int((size * scale).rounded(.up))
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        context.scaleBy(x: scale, y: scale)
        // Each ring replaces the one around it, from the outside in, ending with the slab.
        context.setBlendMode(.copy)
        let slab = CGRect(x: spill, y: spill, width: size - 2 * spill, height: size - 2 * spill)
        let steps = Int((spill * scale).rounded(.up))
        for step in stride(from: steps, through: 0, by: -1) {
            let distance = steps > 0 ? spill * CGFloat(step) / CGFloat(steps) : 0
            let radius = cornerRadius + distance
            context.setFillColor(
                CGColor(
                    srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue),
                    alpha: alpha(atDistance: distance)))
            context.addPath(
                CGPath(
                    roundedRect: slab.insetBy(dx: -distance, dy: -distance), cornerWidth: radius,
                    cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        return context.makeImage()
    }
}
