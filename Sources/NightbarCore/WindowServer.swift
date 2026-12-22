import AppKit

/// Nightbar's link to the window server, the part of macOS that draws every window: the Spaces of
/// each screen, the windows on screen, and what changes about them.
///
/// AppKit only puts windows on the active Space, and macOS posts no notification when the user
/// adds or removes a Space or when the menu bar moves. `SkyLightWindowServer` does all that with
/// SkyLight, the private framework behind the window server. If a future macOS removes its
/// functions, Nightbar gets a `PublicWindowServer`, which does without them (see
/// `WindowServerFactory`).
@MainActor
protocol WindowServer {
    /// Whether the window server reports each move of the menu bar windows (see
    /// `onMenuBarWindowMove`). Without that, a caller has to read the window list to follow the
    /// menu bar.
    var reportsMenuBarWindowMoves: Bool { get }

    /// The Spaces of each of these displays, read in one go, or nil when the window server does not
    /// list Spaces. A display the window server lists no Spaces for is left out.
    func spaces(ofDisplays displayIDs: [CGDirectDisplayID]) -> [CGDirectDisplayID: DisplaySpaces]?

    /// The Spaces a window is on. Empty when the window server does not tell, or the window is not shown.
    func spaceIDs(of window: NSWindow) -> [SpaceID]

    /// Puts windows on a Space. A window that is not shown yet then appears there, not on the
    /// active Space. Does nothing when the window server does not allow it.
    func move(_ windows: [NSWindow], to space: SpaceID)

    /// Takes windows off the Spaces and keeps them in place while the user swipes between Spaces,
    /// as the Dock stays. Windows that join all Spaces slide out with the Space the user leaves and
    /// only appear on the new one once the swipe ends. Does nothing when the window server does not
    /// allow it, so the windows stay on the Spaces they are on.
    func keepInPlaceAcrossSpaces(_ windows: [NSWindow])

    /// The windows on screen now.
    func onScreenWindows() -> WindowSnapshot

    /// Calls `action` on the main actor each time the user adds or removes a Space, for example in
    /// Mission Control, until the observation is cancelled.
    func onSpacesChange(_ action: @escaping @MainActor () -> Void) -> WindowServerObservation

    /// Calls `action` on the main actor each time the window server moves, shows or hides a menu
    /// bar window, until the observation is cancelled. That is once per frame while the menu bar
    /// slides, a few milliseconds before the window list shows the move. Never called when
    /// `reportsMenuBarWindowMoves` is false.
    func onMenuBarWindowMove(_ action: @escaping @MainActor () -> Void) -> WindowServerObservation
}

/// Keeps an action subscribed to a window server event until `cancel()` is called.
@MainActor
final class WindowServerObservation {
    private var cancellation: (@MainActor () -> Void)?

    /// `cancellation` unsubscribes the action. It runs at most once.
    init(cancellation: @escaping @MainActor () -> Void) {
        self.cancellation = cancellation
    }

    /// Stops calling the action.
    func cancel() {
        cancellation?()
        cancellation = nil
    }
}

/// Picks how Nightbar talks to the window server.
@MainActor
enum WindowServerFactory {
    /// The window server Nightbar talks to, picked the first time it is asked for, at launch:
    /// through SkyLight when it loads, which it does only here, and through public API otherwise.
    static let system: any WindowServer = make()

    private static func make() -> any WindowServer {
        guard let skyLight = SkyLight.load() else { return PublicWindowServer() }
        return SkyLightWindowServer(skyLight: skyLight)
    }
}
