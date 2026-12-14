import Foundation

/// The update choices Nightbar remembers between launches, kept in the user defaults.
@MainActor
struct UpdateSettings {
    private static let receivesBetasKey = "ReceivesBetaUpdates"

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// Whether checks for updates include betas. Until the person chooses, a beta build gets betas
    /// and a final release does not.
    func receivesBetas(runningVersion: AppVersion?) -> Bool {
        defaults.object(forKey: Self.receivesBetasKey) as? Bool ?? runningVersion?.isBeta ?? false
    }

    func setReceivesBetas(_ isOn: Bool) {
        defaults.set(isOn, forKey: Self.receivesBetasKey)
    }
}
