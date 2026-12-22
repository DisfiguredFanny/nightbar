import CoreGraphics

/// The edge of the screen the Dock sits on.
enum DockEdge: Equatable {
    case bottom, left, right
}

/// Where the shape behind the Dock goes, worked out from the Dock's area so it can be tested
/// without one.
///
/// The Dock's glass blurs whatever lies behind it, windows included, so a shape in the
/// background color right behind the glass gives the Dock that color. The shape stays inside the
/// glass, or it would show around it: CoreDock's area reaches the screen edge, and the glass
/// stops about 5 points short of it and 1 point inside the area's other edges. These margins and
/// the corners were measured on the Liquid Glass Dock of macOS 26 and later.
enum DockGeometry {
    /// How far the shape stays from the side of the Dock's area that touches the screen edge.
    static let screenEdgeInset: CGFloat = 6
    /// How far the shape stays from the side of the area that faces the screen's middle.
    static let innerInset: CGFloat = 2
    /// How far the shape stays from the two ends of the area.
    static let endInset: CGFloat = 1
    /// How far the color spills out past the glass where the Dock's edges are solid. The glass
    /// blurs what lies about 20 points around it into its edge, so a band inside its rim shows
    /// lighter, the wallpaper's color mixed in. Color outside the glass would mask it, but makes
    /// the Dock look bigger, so it spills only 2 points, and `DockRimShade` darkens the band from
    /// above instead.
    static let spillWidth: CGFloat = 2
    /// How much of the spill, from the glass out, is solid before it fades to nothing.
    static let solidSpillFraction: CGFloat = 0.5
    /// How far outside the shape the shade over the glass's edge begins: past the glass, which
    /// ends 1 point outside the shape, onto the spill.
    static let rimShadeOutset: CGFloat = 2
    /// How far inside the shape the shade over the glass's edge reaches, along the sides that face
    /// away from the screen's edge: over the band the glass shows lighter, short of the icons,
    /// which begin about 15 points inside.
    static let rimShadeWidth: CGFloat = 12
    /// How far inside the shape the shade reaches along the screen's edge: short of the dots
    /// under running apps, about 3 points inside.
    static let rimShadeScreenEdgeWidth: CGFloat = 3
    /// How opaque the shade is just inside the rim, where it starts to fade. How much lighter the
    /// band shows depends on the wallpaper: measured over the Dock's black, this leaves the rows
    /// inside the rim within 2 levels of the Dock's middle on a light wallpaper, from up to 29,
    /// and about 4 levels darker on a dark one.
    static let rimShadeStrength: CGFloat = 0.6
    /// The corner radius of the shape for each point of its thickness. The glass of a Dock 76
    /// points thick has corners of about 22 points.
    static let cornerRadiusPerThickness: CGFloat = 0.32
    /// How far each end of the Dock moved for one tile on the Dock these margins were measured
    /// on, whose shape is 74 points thick (tile size 56): the Dock grew and shrank by 60 points.
    static let measuredTileEndShift: CGFloat = 30
    /// The thickness of that shape.
    static let measuredThickness: CGFloat = 74

    /// The shape behind the Dock, in AppKit coordinates: from the bottom left of the main
    /// display, y upwards. Nil when the Dock hides automatically, as the shape cannot follow it,
    /// or does not run, or its area is on no screen.
    static func backdrop(
        for placement: DockPlacement, screenFrames: [CGRect], mainScreenHeight: CGFloat
    ) -> DockBackdropShape? {
        guard !placement.hidesAutomatically, !placement.rect.isEmpty else { return nil }

        let area = CGRect(
            x: placement.rect.minX, y: mainScreenHeight - placement.rect.maxY,
            width: placement.rect.width, height: placement.rect.height)
        let center = CGPoint(x: area.midX, y: area.midY)
        guard let screenFrame = screenFrames.first(where: { $0.contains(center) }) else { return nil }

        let edge = edge(of: area, on: screenFrame)
        let frame = inset(area, from: edge)
        guard !frame.isEmpty else { return nil }
        return DockBackdropShape(frame: frame, edge: edge, screenFrame: screenFrame)
    }

    /// How far each end of the Dock moves for a tile it gains or loses, at least and at most, for a
    /// shape this thick. Measured at one tile size only: guessing that the margins around the tiles
    /// stay the same at other sizes gives one end of the range, that they scale with the tiles the
    /// other.
    static func tileEndShifts(thickness: CGFloat) -> ClosedRange<CGFloat> {
        let fixedMargins = max(0, measuredTileEndShift + (thickness - measuredThickness) / 2)
        let scaledMargins = thickness * measuredTileEndShift / measuredThickness
        return min(fixedMargins, scaledMargins)...max(fixedMargins, scaledMargins)
    }

    /// The edge the Dock's area touches, or comes closest to: the bottom when it is as close to a
    /// side, as a Dock as wide as the screen is.
    static func edge(of area: CGRect, on screenFrame: CGRect) -> DockEdge {
        let distances: [(DockEdge, CGFloat)] = [
            (.bottom, area.minY - screenFrame.minY),
            (.left, area.minX - screenFrame.minX),
            (.right, screenFrame.maxX - area.maxX),
        ]
        return distances.min { $0.1 < $1.1 }?.0 ?? .bottom
    }

    private static func inset(_ area: CGRect, from edge: DockEdge) -> CGRect {
        switch edge {
        case .bottom:
            CGRect(
                x: area.minX + endInset, y: area.minY + screenEdgeInset,
                width: area.width - 2 * endInset, height: area.height - screenEdgeInset - innerInset)
        case .left:
            CGRect(
                x: area.minX + screenEdgeInset, y: area.minY + endInset,
                width: area.width - screenEdgeInset - innerInset, height: area.height - 2 * endInset)
        case .right:
            CGRect(
                x: area.minX + innerInset, y: area.minY + endInset,
                width: area.width - screenEdgeInset - innerInset, height: area.height - 2 * endInset)
        }
    }
}

/// The shape behind the Dock: a rounded rectangle just inside its glass.
struct DockBackdropShape: Equatable {
    /// In AppKit coordinates.
    let frame: CGRect
    let edge: DockEdge
    /// The frame of the screen the Dock is on.
    let screenFrame: CGRect

    /// How far the shape reaches out from the screen edge.
    var thickness: CGFloat {
        edge == .bottom ? frame.height : frame.width
    }

    var cornerRadius: CGFloat {
        thickness * DockGeometry.cornerRadiusPerThickness
    }

    /// How long the shape is from end to end.
    var length: CGFloat {
        edge == .bottom ? frame.width : frame.height
    }

    /// How long the screen's edge the Dock sits on is.
    var screenLength: CGFloat {
        edge == .bottom ? screenFrame.width : screenFrame.height
    }

    /// The band the shape grows and shrinks in: along all of the screen's edge, as thick as the
    /// shape and the color spilling past the glass, a point outside it, on either side, within the
    /// screen.
    var track: CGRect {
        let spill = 1 + DockGeometry.spillWidth
        let band =
            edge == .bottom
            ? CGRect(
                x: screenFrame.minX, y: frame.minY - spill, width: screenFrame.width, height: frame.height + 2 * spill)
            : CGRect(
                x: frame.minX - spill, y: screenFrame.minY, width: frame.width + 2 * spill, height: screenFrame.height)
        return band.intersection(screenFrame)
    }

    /// Where the shade over the glass's edge lies (see `DockRimShade`).
    var rimShadeFrame: CGRect {
        frame.insetBy(dx: -DockGeometry.rimShadeOutset, dy: -DockGeometry.rimShadeOutset)
    }

    var rimShadeCornerRadius: CGFloat {
        cornerRadius + DockGeometry.rimShadeOutset
    }

    /// The shape with both ends moved out by `distance`, or pulled in where it is negative. A shape
    /// too short to pull in that far stays as it is.
    func withEnds(movedOutBy distance: CGFloat) -> Self {
        let moved = edge == .bottom ? frame.insetBy(dx: -distance, dy: 0) : frame.insetBy(dx: 0, dy: -distance)
        return moved.isEmpty ? self : Self(frame: moved, edge: edge, screenFrame: screenFrame)
    }
}
