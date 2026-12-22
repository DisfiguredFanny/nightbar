import Foundation

/// Which apps keep their tile in the Dock when they quit, read from the Dock's preferences.
///
/// An app the user did not keep in the Dock takes its tile with it when it quits, and the Dock
/// shrinks by that tile.
enum DockTiles {
    /// The Finder is always in the Dock, though its preferences leave it out.
    private static let finderBundleID = "com.apple.finder"

    /// Whether the app with this bundle ID keeps its tile in the Dock when it quits. Reading
    /// another app's preferences needs no permission outside the App Sandbox.
    static func isKept(bundleID: String) -> Bool {
        let persistentApps = UserDefaults(suiteName: "com.apple.dock")?.array(forKey: "persistent-apps") ?? []
        return keptBundleIDs(persistentApps: persistentApps).contains(bundleID)
    }

    /// Whether the Dock shows recent apps, as it does unless the user turned it off. There an app
    /// that launches or quits may move between the running and the recent apps, so whether the
    /// Dock grows or shrinks is not known.
    static var showsRecents: Bool {
        UserDefaults(suiteName: "com.apple.dock")?.object(forKey: "show-recents") as? Bool ?? true
    }

    /// The bundle IDs of the apps kept in the Dock, from its `persistent-apps` preference, the
    /// Finder included.
    static func keptBundleIDs(persistentApps: [Any]) -> Set<String> {
        let kept = persistentApps.compactMap { app in
            ((app as? [String: Any])?["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
        }
        return Set(kept).union([finderBundleID])
    }
}
