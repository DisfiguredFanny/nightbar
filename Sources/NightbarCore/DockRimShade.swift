import CoreGraphics

/// The image drawn over the edge of the Dock's glass where its edges are solid: the Dock's color
/// over the rim, covering its light highlight, then fading inward over the band the glass shows
/// lighter (see `DockGeometry.rimShadeWidth`). Along the screen's edge it stays narrow, clear of
/// the dots under running apps.
///
/// Its middle is clear, and it stretches along its middle row and column (`contentsCenter`), so
/// one image fits the Dock at any length, and Core Animation resizes it with the Dock.
struct DockRimShade: Equatable {
    /// The edge of the screen the Dock is on, along which the shade stays narrow.
    let edge: DockEdge
    /// The corner radius of the image's outer edge.
    let cornerRadius: CGFloat
    let color: SRGBColor
    /// Pixels per point.
    let scale: CGFloat

    /// How far the shade reaches in from its outer edge on the side along the screen's edge, and
    /// on the others.
    var screenEdgeWidth: CGFloat {
        DockGeometry.rimShadeScreenEdgeWidth + DockGeometry.rimShadeOutset
    }

    var width: CGFloat {
        DockGeometry.rimShadeWidth + DockGeometry.rimShadeOutset
    }

    /// How far the shade is solid from its outer edge: over the glass's rim, to a point inside
    /// the shape, on every side.
    static var opaqueWidth: CGFloat {
        DockGeometry.rimShadeOutset + 1
    }

    /// How far in from the outer edge the side along the screen's edge is when the others are
    /// `inset` in: as far over the rim, then only as far as its narrower fade allows.
    private func screenEdgeInset(_ inset: CGFloat) -> CGFloat {
        let opaque = Self.opaqueWidth
        guard inset > opaque else { return inset }
        return opaque + (inset - opaque) * (screenEdgeWidth - opaque) / (width - opaque)
    }

    /// A distance in from each side of the image.
    private struct Sides {
        let minX: CGFloat
        let maxX: CGFloat
        let minY: CGFloat
        let maxY: CGFloat
    }

    /// How far in from the outer edge each side is when the shade is `inset` in.
    private func insets(_ inset: CGFloat) -> Sides {
        let narrow = screenEdgeInset(inset)
        switch edge {
        case .bottom: return Sides(minX: inset, maxX: inset, minY: narrow, maxY: inset)
        case .left: return Sides(minX: narrow, maxX: inset, minY: inset, maxY: inset)
        case .right: return Sides(minX: inset, maxX: narrow, minY: inset, maxY: inset)
        }
    }

    /// How far the straight part of each side begins from the image's edges, in points.
    private var margins: Sides {
        let sides = insets(width)
        return Sides(
            minX: sides.minX + cornerRadius, maxX: sides.maxX + cornerRadius, minY: sides.minY + cornerRadius,
            maxY: sides.maxY + cornerRadius)
    }

    /// The image's size in points: the margins on each side, and one point between them to
    /// stretch.
    var size: CGSize {
        let margins = margins
        return CGSize(width: margins.minX + margins.maxX + 1, height: margins.minY + margins.maxY + 1)
    }

    /// The point between the margins that stretches, in the unit coordinates Core Animation takes.
    var contentsCenter: CGRect {
        let size = size
        let margins = margins
        return CGRect(
            x: margins.minX / size.width, y: margins.minY / size.height, width: 1 / size.width,
            height: 1 / size.height)
    }

    /// How opaque the color is at `share` of the way in from the outer edge to where the shade
    /// ends: solid over the rim, then fading, slowly at first, as the lighter band does.
    static func alpha(atShare share: CGFloat) -> CGFloat {
        let opaque = opaqueWidth / (DockGeometry.rimShadeWidth + DockGeometry.rimShadeOutset)
        guard share > opaque else { return 1 }
        guard share < 1 else { return 0 }
        let fade = (share - opaque) / (1 - opaque)
        return DockGeometry.rimShadeStrength * (1 - fade * fade)
    }

    /// Draws the image, or nil should the drawing fail.
    func makeImage() -> CGImage? {
        let size = size
        guard
            let space = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil, width: Int((size.width * scale).rounded(.up)),
                height: Int((size.height * scale).rounded(.up)), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }

        context.scaleBy(x: scale, y: scale)
        // Each ring replaces the one around it, from the outside in, ending with the clear middle.
        context.setBlendMode(.copy)
        let outer = CGRect(origin: .zero, size: size)
        let steps = Int((width * scale).rounded(.up))
        for step in 0...steps {
            let share = CGFloat(step) / CGFloat(steps)
            let inset = width * share
            let sides = insets(inset)
            let rect = CGRect(
                x: outer.minX + sides.minX, y: outer.minY + sides.minY, width: outer.width - sides.minX - sides.maxX,
                height: outer.height - sides.minY - sides.maxY)
            let radius = max(0, cornerRadius - inset)
            context.setFillColor(
                CGColor(
                    srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue),
                    alpha: Self.alpha(atShare: share)))
            context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.fillPath()
        }
        return context.makeImage()
    }
}
