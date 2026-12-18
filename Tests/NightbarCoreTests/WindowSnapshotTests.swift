import CoreGraphics
import Testing

@testable import NightbarCore

struct WindowSnapshotTests {
    private let display = CGRect(x: 0, y: 0, width: 1728, height: 1117)

    private func showsFullScreenApp(_ bounds: CGRect, layer: Int = 0) -> Bool {
        WindowSnapshot(windows: [OnScreenWindow(layer: layer, ownerName: "VLC", bounds: bounds)])
            .showsFullScreenApp(onDisplay: display)
    }

    @Test func windowCoveringWholeDisplayIsFullScreen() {
        #expect(showsFullScreenApp(display))
    }

    @Test func maximisedWindowBelowMenuBarIsNotFullScreen() {
        let maximised = CGRect(x: 0, y: 33, width: 1728, height: 1084)

        #expect(!showsFullScreenApp(maximised))
    }

    @Test func windowOnAnotherDisplayIsNotFullScreen() {
        let otherDisplay = CGRect(x: 1728, y: 0, width: 2560, height: 1440)

        #expect(!showsFullScreenApp(otherDisplay))
    }

    /// Only app windows count, not windows above them that cover the display, such as a screen saver.
    @Test func windowAboveTheAppLevelIsNotFullScreen() {
        #expect(!showsFullScreenApp(display, layer: Int(CGWindowLevelForKey(.screenSaverWindow))))
    }
}
