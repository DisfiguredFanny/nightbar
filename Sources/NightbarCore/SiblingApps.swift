import AppKit

/// Nightbar and Nightbar (beta) are separate apps that both darken the menu bar, so only one of them
/// may run at a time: the one opened last quits the other.
@MainActor
enum SiblingApps {
    private static let bundleIdentifiers = ["local.nightbar.Nightbar", "local.nightbar.Nightbar.beta"]

    /// The other Nightbar apps' bundle identifiers. Outside an app bundle there is no identifier to go by,
    /// so none are named.
    static func others(than bundleIdentifier: String?) -> [String] {
        guard let bundleIdentifier, bundleIdentifiers.contains(bundleIdentifier) else { return [] }
        return bundleIdentifiers.filter { $0 != bundleIdentifier }
    }

    /// Asks the other Nightbar apps that are running to quit.
    static func quitOthers() {
        for identifier in others(than: Bundle.main.bundleIdentifier) {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: identifier) {
                app.terminate()
            }
        }
    }
}
