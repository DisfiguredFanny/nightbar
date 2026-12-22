import CoreFoundation

/// The tiles the Dock is about to gain or lose, and the shape that fits its glass meanwhile.
///
/// The Dock reports a new size only once it has animated to it, so `DockBackdrop` predicts the
/// size from apps that launch and quit, and moves the shape's ends along with the glass. The shape
/// must stay inside the glass, so until the Dock has shown how far one tile moves its ends at this
/// thickness, the ends move out by the least a tile could take and pull in by the most (see
/// `DockGeometry.tileEndShifts(thickness:)`).
struct DockTilePrediction: Equatable {
    /// How far one tile moved each end of the Dock, as last seen.
    private struct LearnedShift: Equatable {
        /// The thickness of the shape it was seen at.
        let thickness: CGFloat
        let endShift: CGFloat
    }

    /// The tiles the Dock is about to gain, less those it is about to lose.
    private(set) var pendingTiles = 0
    private var learnedShift: LearnedShift?

    /// Whether the Dock is about to change size.
    var isPending: Bool {
        pendingTiles != 0
    }

    /// An app launched that the Dock gives a tile of its own.
    mutating func tileWillAppear() {
        pendingTiles += 1
    }

    /// An app quit whose tile the Dock takes away.
    mutating func tileWillLeave() {
        pendingTiles -= 1
    }

    /// The Dock did not change size as predicted, so the shape goes back to the size it reports.
    mutating func forget() {
        pendingTiles = 0
    }

    /// The shape for the Dock once it has gained or lost the pending tiles, from the shape for
    /// the area it reports now. A Dock that would grow along all of its screen's edge shrinks its
    /// tiles instead, so there the shape waits for the Dock to report its size.
    func shape(from reported: DockBackdropShape) -> DockBackdropShape {
        let shifts = endShifts(thickness: reported.thickness)
        if pendingTiles > 0 {
            let grown = reported.withEnds(movedOutBy: CGFloat(pendingTiles) * shifts.lowerBound)
            return grown.length + 2 * reported.thickness <= reported.screenLength ? grown : reported
        }
        if pendingTiles < 0 {
            return reported.withEnds(movedOutBy: CGFloat(pendingTiles) * shifts.upperBound)
        }
        return reported
    }

    /// The Dock reported a new area, so the tiles it gained or lost there are no longer pending.
    /// A tile's worth of change, with one tile pending, shows how far a tile moves its ends.
    mutating func dockDidReport(from old: DockBackdropShape?, to new: DockBackdropShape?) {
        guard isPending else { return }
        guard let old, let new, old.edge == new.edge, old.thickness == new.thickness else {
            forget()
            return
        }
        let endShift = (new.length - old.length) / 2
        guard endShift != 0 else { return }
        guard (endShift > 0) == (pendingTiles > 0) else {
            forget()
            return
        }

        let estimate = DockGeometry.tileEndShifts(thickness: new.thickness)
        if abs(pendingTiles) == 1, abs(endShift) >= estimate.lowerBound / 2, abs(endShift) <= estimate.upperBound * 2 {
            learnedShift = LearnedShift(thickness: new.thickness, endShift: abs(endShift))
        }
        let shifts = endShifts(thickness: new.thickness)
        let tiles = max(1, Int((abs(endShift) / ((shifts.lowerBound + shifts.upperBound) / 2)).rounded()))
        pendingTiles = pendingTiles > 0 ? max(0, pendingTiles - tiles) : min(0, pendingTiles + tiles)
    }

    /// How far each end moves for a tile: exactly as seen, or else as `DockGeometry` estimates.
    private func endShifts(thickness: CGFloat) -> ClosedRange<CGFloat> {
        if let learnedShift, learnedShift.thickness == thickness {
            return learnedShift.endShift...learnedShift.endShift
        }
        return DockGeometry.tileEndShifts(thickness: thickness)
    }
}
