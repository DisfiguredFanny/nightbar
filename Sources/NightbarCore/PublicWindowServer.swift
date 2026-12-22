import AppKit

/// The window server through public API only, for when SkyLight cannot be loaded.
///
/// It lists no Spaces, cannot put windows on a Space that is not active, and reports no events, so
/// Nightbar covers each Space the first time it becomes active and reads the window list to
/// follow the menu bar. It still reads the windows on screen.
struct PublicWindowServer {}

extension PublicWindowServer: WindowServer {
    var reportsMenuBarWindowMoves: Bool { false }

    func spaces(ofDisplays _: [CGDirectDisplayID]) -> [CGDirectDisplayID: DisplaySpaces]? { nil }

    func spaceIDs(of _: NSWindow) -> [SpaceID] { [] }

    func move(_: [NSWindow], to _: SpaceID) {}

    func keepInPlaceAcrossSpaces(_: [NSWindow]) {}

    func onScreenWindows() -> WindowSnapshot {
        WindowList.onScreenWindows()
    }

    func onSpacesChange(_: @escaping @MainActor () -> Void) -> WindowServerObservation {
        WindowServerObservation {}
    }

    func onMenuBarWindowMove(_: @escaping @MainActor () -> Void) -> WindowServerObservation {
        WindowServerObservation {}
    }
}
