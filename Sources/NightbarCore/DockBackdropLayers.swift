import AppKit

/// The layers that draw the shape behind the Dock (see `DockSlab`) and the shade over the edge of
/// its glass (see `DockRimShade`) in the two windows of `DockBackdrop`, and move them with the
/// Dock.
@MainActor
final class DockBackdropLayers {
    /// In the window just below the Dock.
    let shapeLayer = CALayer()
    /// In the window just above the Dock.
    let rimLayer = CALayer()
    /// Whether the Dock's edges are solid rather than glass.
    private(set) var isEdgeSolid = true
    /// What the shape is drawn from now.
    private var slab: DockSlab?
    /// What the shade over the glass's edge is drawn from now.
    private var rimShade: DockRimShade?
    private var color = SRGBColor.black

    /// How far the slab reaches past the shape: to the glass's edge where the edges are solid, as
    /// the color spills past it anyway.
    private var slabOutset: CGFloat {
        isEdgeSolid ? 1 : 0
    }

    init() {
        // The layers move only as `place(_:animatedFor:)` animates them, and change at once.
        for layer in [shapeLayer, rimLayer] {
            layer.actions = ["bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "opacity": NSNull()]
        }
    }

    /// Draws in `color`, with `opacity` from 0 to 1, once `draw(for:)` draws again.
    func setColor(_ color: SRGBColor, opacity: Float) {
        self.color = color
        shapeLayer.opacity = opacity
        rimLayer.opacity = opacity
    }

    /// Makes the Dock's edges solid, or leaves them glass, once `draw(for:)` draws again.
    func setEdgeSolid(_ isSolid: Bool) {
        isEdgeSolid = isSolid
    }

    /// Draws the shape and the shade for the shape's thickness and edge, the screen's pixels and
    /// the color, unless they are drawn already.
    func draw(for shape: DockBackdropShape) {
        let scale = NSScreen.screens.first { $0.frame == shape.screenFrame }?.backingScaleFactor ?? 2
        let neededSlab = DockSlab(
            cornerRadius: shape.cornerRadius + slabOutset, spill: isEdgeSolid ? DockGeometry.spillWidth : 0,
            color: color, scale: scale)
        if neededSlab != slab {
            slab = neededSlab
            show(neededSlab.makeImage(), scale: scale, center: neededSlab.contentsCenter, in: shapeLayer)
        }
        let neededShade = DockRimShade(
            edge: shape.edge, cornerRadius: shape.rimShadeCornerRadius, color: color, scale: scale)
        if neededShade != rimShade {
            rimShade = neededShade
            show(neededShade.makeImage(), scale: scale, center: neededShade.contentsCenter, in: rimLayer)
        }
    }

    /// Moves the shape, and the shade over the glass's edge, to `shape`, in windows that span
    /// its track, at a steady pace from where they are drawn now over `duration`, or at once when
    /// that is nil.
    func place(_ shape: DockBackdropShape, animatedFor duration: CFTimeInterval?) {
        let reach = slabOutset + (isEdgeSolid ? DockGeometry.spillWidth : 0)
        let origin = shape.track.origin
        move(shapeLayer, to: shape.frame.insetBy(dx: -reach, dy: -reach), from: origin, duration: duration)
        move(rimLayer, to: shape.rimShadeFrame, from: origin, duration: duration)
    }

    private func show(_ image: CGImage?, scale: CGFloat, center: CGRect, in layer: CALayer) {
        layer.contents = image
        layer.contentsScale = scale
        layer.contentsCenter = center
    }

    /// Moves the layer to `frame`, given in AppKit coordinates, in a window at `origin`.
    private func move(_ layer: CALayer, to frame: CGRect, from origin: CGPoint, duration: CFTimeInterval?) {
        let drawn = layer.presentation() ?? layer
        let from = (bounds: drawn.bounds, position: drawn.position)
        layer.removeAllAnimations()
        layer.frame = frame.offsetBy(dx: -origin.x, dy: -origin.y)
        guard let duration else { return }
        animate(layer, "bounds", from: NSValue(rect: from.bounds), duration: duration)
        animate(layer, "position", from: NSValue(point: from.position), duration: duration)
    }

    private func animate(_ layer: CALayer, _ keyPath: String, from value: Any, duration: CFTimeInterval) {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = value
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(animation, forKey: keyPath)
    }
}
