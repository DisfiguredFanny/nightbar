import Foundation
import Testing

@testable import NightbarCore

@MainActor
struct UpdateSettingsTests {
    private let defaults = ScratchDefaults()

    @Test(arguments: [("1.0.1", false), ("1.1.0-beta.1", true)])
    func betasFollowTheRunningVersionUntilChosen(version: String, receivesBetas: Bool) {
        let settings = UpdateSettings(defaults: defaults.defaults)

        #expect(settings.receivesBetas(runningVersion: AppVersion(version)) == receivesBetas)
    }

    @Test func anUnknownVersionGetsNoBetas() {
        #expect(!UpdateSettings(defaults: defaults.defaults).receivesBetas(runningVersion: nil))
    }

    @Test(arguments: [("1.0.1", true), ("1.1.0-beta.1", false)])
    func remembersTheChoiceWhateverTheVersion(version: String, choice: Bool) {
        UpdateSettings(defaults: defaults.defaults).setReceivesBetas(choice)

        let settings = UpdateSettings(defaults: defaults.defaults)
        #expect(settings.receivesBetas(runningVersion: AppVersion(version)) == choice)
    }
}

/// User defaults of their own, so tests neither read nor change Nightbar's real settings.
/// The suite is removed when the tests are done with it.
final class ScratchDefaults {
    private let suiteName = "NightbarTests.\(UUID().uuidString)"
    let defaults: UserDefaults

    /// A fresh suite name is always valid, and falling back to `.standard` would touch the real settings.
    init() {
        defaults = UserDefaults(suiteName: suiteName)!
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }
}
