import AppKit

@testable import NightbarCore

/// Stands in for the window server: lists the Spaces a test sets for each display, and keeps the
/// Space of each overlay it makes, as macOS keeps the Space of each window. An overlay appears on
/// the Space it is made for, or on the Space its display shows when made for none.
@MainActor
final class FakeWindowServer {
    /// The desktops of each display, in Mission Control order. Nil to list no Spaces, as without
    /// SkyLight; overlays then still appear on the Space their display shows.
    var desktops: [CGDirectDisplayID: [SpaceID]]? = [:]
    /// The Space each display shows. Not among its desktops while it is the Space of a full-screen app.
    var activeSpaces: [CGDirectDisplayID: SpaceID] = [:]
    /// How many times the list of Spaces was read.
    private(set) var spaceListReads = 0
    /// Every overlay made, closed or not, in the order they were made.
    private(set) var overlays: [FakeOverlay] = []
    private var overlaySpaces: [ObjectIdentifier: SpaceID] = [:]

    /// Makes an overlay on `space`, or on the Space the screen's display shows when nil.
    func makeOverlay(on screen: FakeScreen, kind: SpaceKind, space: SpaceID?) -> FakeOverlay {
        let overlay = FakeOverlay(displayID: screen.displayID, kind: kind, windowServer: self)
        overlaySpaces[ObjectIdentifier(overlay)] = space ?? screen.displayID.flatMap { activeSpaces[$0] }
        overlays.append(overlay)
        return overlay
    }

    /// The overlays on a Space that are not closed, in the order they were made.
    func openOverlays(on space: SpaceID) -> [FakeOverlay] {
        overlays.filter { !$0.isClosed && overlaySpaces[ObjectIdentifier($0)] == space }
    }

    /// Removes a Space as the user does in Mission Control, or as macOS does when the user leaves a
    /// full-screen app: macOS moves the Space's windows to another Space.
    func removeSpace(_ space: SpaceID, movingWindowsTo target: SpaceID) {
        for (overlay, overlaySpace) in overlaySpaces where overlaySpace == space {
            overlaySpaces[overlay] = target
        }
        desktops = desktops?.mapValues { $0.filter { $0 != space } }
    }

    /// The Space of an overlay, as far as the window server tells: nothing without a Space list.
    func space(of overlay: FakeOverlay) -> SpaceID? {
        desktops == nil ? nil : overlaySpaces[ObjectIdentifier(overlay)]
    }

    /// Whether an overlay is on the Space its display shows.
    func isOnActiveSpace(_ overlay: FakeOverlay) -> Bool {
        guard let displayID = overlay.displayID else { return false }
        return overlaySpaces[ObjectIdentifier(overlay)] == activeSpaces[displayID]
    }
}

extension FakeWindowServer: WindowServer {
    var reportsMenuBarWindowMoves: Bool { false }

    func spaces(ofDisplays displayIDs: [CGDirectDisplayID]) -> [CGDirectDisplayID: DisplaySpaces]? {
        spaceListReads += 1
        guard let desktops else { return nil }
        return displayIDs.reduce(into: [:]) { spaces, displayID in
            guard let desktopIDs = desktops[displayID] else { return }
            spaces[displayID] = DisplaySpaces(
                displayIdentifier: "\(displayID)", currentSpaceID: activeSpaces[displayID], desktopIDs: desktopIDs)
        }
    }

    /// Space coverage asks overlays for their Space, never windows.
    func spaceIDs(of _: NSWindow) -> [SpaceID] { [] }

    func onScreenWindows() -> WindowSnapshot {
        WindowSnapshot(windows: [])
    }

    func move(_: [NSWindow], to _: SpaceID) {}

    func keepInPlaceAcrossSpaces(_: [NSWindow]) {}

    func onMenuBarWindowMove(_: @escaping @MainActor () -> Void) -> WindowServerObservation {
        WindowServerObservation {}
    }

    func onSpacesChange(_: @escaping @MainActor () -> Void) -> WindowServerObservation {
        WindowServerObservation {}
    }
}
