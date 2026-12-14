import Sparkle

/// Keeps Nightbar up to date with Sparkle.
///
/// Info.plist names the feed (`SUFeedURL`): the stable app follows final releases and Nightbar (beta)
/// follows betas, so each app stays on its own channel. Sparkle checks once a day and installs an
/// update only when the download is signed with the key in `SUPublicEDKey`.
@MainActor
final class Updater {
    private let controller: SPUStandardUpdaterController

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: Self.runsFromAppBundle,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
    }

    /// False while Sparkle is busy or did not start, for example outside an app bundle.
    var canCheckForUpdates: Bool {
        controller.updater.canCheckForUpdates
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }

    /// Run with `swift run`, Nightbar has no Info.plist to name a feed, and Sparkle would show an error
    /// at launch if it started.
    private static var runsFromAppBundle: Bool {
        Bundle.main.bundleURL.pathExtension == "app"
    }
}
