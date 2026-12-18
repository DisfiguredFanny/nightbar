import Testing

@testable import NightbarCore

/// The rules for which Space gets an overlay, with a window server, overlays and a reveal watcher
/// that tests set up. Display 1 has Spaces 11 to 19, display 2 has Spaces 21 to 29.
@MainActor
struct SpaceCoverageTests {
    private static let builtIn = FakeScreen(displayID: 1)
    private static let external = FakeScreen(displayID: 2)

    private let windowServer: FakeWindowServer
    private let fullScreenApps: FakeFullScreenApps
    private let coverage: SpaceCoverage<FakeScreen>

    init() {
        let windowServer = FakeWindowServer()
        let fullScreenApps = FakeFullScreenApps()
        let coverage = SpaceCoverage<FakeScreen>(windowServer: windowServer, fullScreenApps: fullScreenApps) {
            windowServer.makeOverlay(on: $0, kind: $1, space: $2)
        }
        fullScreenApps.onChange = { coverage.fullScreenAppsDidChange() }
        self.windowServer = windowServer
        self.fullScreenApps = fullScreenApps
        self.coverage = coverage
    }

    /// The kinds of the open overlays on a Space, in the order they were made.
    private func kinds(on space: SpaceID) -> [SpaceKind] {
        windowServer.openOverlays(on: space).map(\.kind)
    }

    /// The one open overlay on a Space.
    private func overlay(on space: SpaceID) throws -> FakeOverlay {
        let overlays = windowServer.openOverlays(on: space)
        try #require(overlays.count == 1)
        return overlays[0]
    }

    // MARK: - Making and keeping overlays

    @Test func activeSpaceAndOtherDesktopsGetOneOverlayEach() throws {
        windowServer.desktops = [1: [11, 12, 13], 2: [21, 22]]
        windowServer.activeSpaces = [1: 11, 2: 22]

        coverage.cover([Self.builtIn, Self.external])

        for space: SpaceID in [11, 12, 13, 21, 22] {
            #expect(kinds(on: space) == [.desktop])
        }
        #expect(windowServer.overlays.count == 5)
        #expect(try overlay(on: 13).displayID == 1)
        #expect(try overlay(on: 21).displayID == 2)
    }

    @Test func secondPassMakesNothingNew() {
        windowServer.desktops = [1: [11, 12], 2: [21]]
        windowServer.activeSpaces = [1: 12, 2: 21]
        coverage.cover([Self.builtIn, Self.external])
        let made = windowServer.overlays.count

        coverage.cover([Self.builtIn, Self.external])

        #expect(windowServer.overlays.count == made)
        #expect(windowServer.overlays.allSatisfy { !$0.isClosed })
    }

    @Test func closingOverlaysLetsTheNextPassMakeThemAgain() {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        coverage.cover([Self.builtIn])

        coverage.closeOverlays()
        #expect(windowServer.overlays.allSatisfy { $0.isClosed })

        coverage.cover([Self.builtIn])
        #expect(kinds(on: 11) == [.desktop])
        #expect(kinds(on: 12) == [.desktop])
    }

}

// MARK: - Two overlays on one Space

extension SpaceCoverageTests {

    /// macOS moves the windows of a removed desktop to another Space, which then has two overlays.
    @Test func removedDesktopLeavesOneOverlay() throws {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        coverage.cover([Self.builtIn])
        let first = try overlay(on: 11)

        windowServer.removeSpace(12, movingWindowsTo: 11)
        coverage.cover([Self.builtIn])

        let kept = try overlay(on: 11)
        #expect(kept === first)
    }

    /// Leaving a full-screen app moves the overlay of its Space, made first here, to the desktop:
    /// the desktop's own overlay stays, as the other lacks the corners.
    @Test func leavingFullScreenAppKeepsTheDesktopOverlay() throws {
        windowServer.desktops = [1: [11]]
        windowServer.activeSpaces = [1: 19]
        coverage.cover([Self.builtIn])
        let fullScreen = try overlay(on: 19)
        let desktop = try overlay(on: 11)
        #expect(fullScreen.kind == .fullScreen)

        windowServer.activeSpaces = [1: 11]
        windowServer.removeSpace(19, movingWindowsTo: 11)
        coverage.cover([Self.builtIn])

        let kept = try overlay(on: 11)
        #expect(kept === desktop)
        #expect(fullScreen.isClosed)
    }

    // MARK: - Kinds of Space

    @Test func fullScreenSpaceThatBecomesADesktopGetsADesktopOverlay() throws {
        windowServer.desktops = [1: [11]]
        windowServer.activeSpaces = [1: 19]
        coverage.cover([Self.builtIn])
        let fullScreen = try overlay(on: 19)

        windowServer.desktops = [1: [11, 19]]
        coverage.cover([Self.builtIn])

        #expect(fullScreen.isClosed)
        #expect(kinds(on: 19) == [.desktop])
    }

    @Test func desktopThatBecomesAFullScreenSpaceGetsAFullScreenOverlay() throws {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        coverage.cover([Self.builtIn])
        let desktop = try overlay(on: 11)

        windowServer.desktops = [1: [12]]
        coverage.cover([Self.builtIn])

        #expect(desktop.isClosed)
        #expect(kinds(on: 11) == [.fullScreen])
    }

    /// Without SkyLight there is no Space list: every Space counts as a desktop, and gets its overlay
    /// the first time it is active.
    @Test func withoutSpaceListOnlyTheActiveSpaceIsCoveredAsADesktop() {
        windowServer.desktops = nil
        windowServer.activeSpaces = [1: 19]
        coverage.cover([Self.builtIn])

        #expect(windowServer.overlays.count == 1)
        #expect(kinds(on: 19) == [.desktop])

        windowServer.activeSpaces = [1: 12]
        coverage.cover([Self.builtIn])

        #expect(windowServer.overlays.count == 2)
        #expect(kinds(on: 12) == [.desktop])
        #expect(kinds(on: 19) == [.desktop])
    }

}

// MARK: - Telling the overlays

extension SpaceCoverageTests {

    @Test func everyOverlayGetsTheBehaviourOfItsSpaceEachPass() {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        coverage.cover([Self.builtIn])
        windowServer.activeSpaces = [1: 12]
        coverage.cover([Self.builtIn])

        #expect(windowServer.overlays.map(\.behaviorUpdateCount) == [2, 2])
    }

    @Test func shadingAndColorsReachTheOverlaysOfEverySpace() {
        let red = MenuBarColors(background: SRGBColor(red: 0.6, green: 0, blue: 0), text: nil)
        windowServer.desktops = [1: [11, 12], 2: [21]]
        windowServer.activeSpaces = [1: 11, 2: 21]
        coverage.cover([Self.builtIn, Self.external])

        coverage.setShading(.lightMenuBar)
        coverage.setColors(red)

        #expect(windowServer.overlays.allSatisfy { $0.shading == .lightMenuBar && $0.colors == red })
    }

    /// An overlay that slides back in keeps whether an app covered its screen when it last showed,
    /// so it never shows its corners over a video in full screen (b8a93bf).
    @Test func overlaysOfOtherSpacesKeepTheirCoveredStateAndAreNotRevealed() throws {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        fullScreenApps.coveredOnScreen = [1]
        fullScreenApps.revealedOnScreen = [1]
        coverage.cover([Self.builtIn])
        let first = try overlay(on: 11)
        let second = try overlay(on: 12)
        #expect(first.toldCovered == [true])
        #expect(first.toldRevealed == [true])
        #expect(second.toldCovered.isEmpty)
        #expect(second.toldRevealed == [false])

        windowServer.activeSpaces = [1: 12]
        fullScreenApps.coveredOnScreen = []
        fullScreenApps.revealedOnScreen = []
        coverage.cover([Self.builtIn])

        #expect(first.toldCovered == [true])
        #expect(first.toldRevealed == [true, false])
        #expect(second.toldCovered == [false])
        #expect(second.toldRevealed == [false, false])
    }

    /// After a Space change the overlays learn what is on screen now, not what the watcher read on
    /// the Space before (36813e4).
    @Test func windowListIsReadBeforeTheOverlaysAreTold() throws {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        coverage.cover([Self.builtIn])
        let second = try overlay(on: 12)

        windowServer.activeSpaces = [1: 12]
        fullScreenApps.coveredOnScreen = [1]
        coverage.cover([Self.builtIn])

        #expect(fullScreenApps.readCount == 2)
        #expect(second.toldCovered == [true])
    }

    /// A reading that changes what the watcher reports does not tell the overlays a second time
    /// during a pass, but does outside one.
    @Test func overlaysAreToldOncePerPass() {
        windowServer.desktops = [1: [11, 12]]
        windowServer.activeSpaces = [1: 11]
        fullScreenApps.coveredOnScreen = [1]
        coverage.cover([Self.builtIn])

        #expect(windowServer.overlays.map(\.toldRevealed.count) == [1, 1])

        fullScreenApps.coveredOnScreen = []
        fullScreenApps.readWindowList()

        #expect(windowServer.overlays.map(\.toldRevealed.count) == [2, 2])
    }

    @Test func spaceListIsReadOncePerPass() {
        windowServer.desktops = [1: [11, 12], 2: [21, 22]]
        windowServer.activeSpaces = [1: 11, 2: 21]

        coverage.cover([Self.builtIn, Self.external])
        #expect(windowServer.spaceListReads == 1)

        coverage.cover([Self.builtIn, Self.external])
        #expect(windowServer.spaceListReads == 2)
    }
}
