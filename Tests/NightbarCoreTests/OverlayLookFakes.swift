@testable import NightbarCore

/// Stands in for the windows of a screen overlay: records each change `OverlayLook` makes, in
/// order, and what the windows would show after them.
@MainActor
final class RecordingSurface: OverlaySurface {
    /// What the windows show, as far as the changes so far tell.
    struct Shown: Equatable {
        var remaps: [ColorRemap] = []
        var reading = ColorRemapView.Reading.asIs
        var palette = ColorRemap.Palette.blackAndWhite
        var isContrastLayerHidden = false
        var backingGrey: Float = 0
        var isBackingHidden = false
        var background = SRGBColor.black
        var areCornersHidden = false
    }

    private(set) var shown = Shown()
    private var changes: [OverlayLook.Change] = []

    func apply(_ change: OverlayLook.Change) {
        changes.append(change)
        switch change {
        case .contrastRemaps(let remaps): shown.remaps = remaps
        case .contrastReading(let reading): shown.reading = reading
        case .contrastPalette(let palette): shown.palette = palette
        case .contrastLayerHidden(let isHidden): shown.isContrastLayerHidden = isHidden
        case .backingGrey(let white): shown.backingGrey = white
        case .backingHidden(let isHidden): shown.isBackingHidden = isHidden
        case .background(let color): shown.background = color
        case .cornersHidden(let isHidden): shown.areCornersHidden = isHidden
        }
    }

    /// The changes made since the last call, in order.
    func takeChanges() -> [OverlayLook.Change] {
        defer { changes = [] }
        return changes
    }
}

/// Stands in for the screen a look switch waits for: a step goes on only when the test shows the
/// frames.
@MainActor
final class SteppedFrames: FrameWaiting {
    private var waiting: [CheckedContinuation<Void, Never>] = []

    /// Whether a look switch waits for the screen.
    var isWaiting: Bool {
        !waiting.isEmpty
    }

    func waitForScreen() async {
        await withCheckedContinuation { waiting.append($0) }
    }

    /// Lets every switch waiting for the screen go on, and runs them until they wait again or end.
    func showFrames() async {
        let resumed = waiting
        waiting = []
        for continuation in resumed {
            continuation.resume()
        }
        await runSwitches()
    }
}

/// Runs the look switches started so far until they wait for the screen or end. They run on the
/// main actor, after the test lets it go.
@MainActor
func runSwitches() async {
    for _ in 0..<10 {
        await Task.yield()
    }
}
