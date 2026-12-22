import Foundation
import Testing

@testable import NightbarCore

@MainActor
struct NightbarSettingsTests {
    @Test func newInstallStartsOnWithStandardSettings() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)

            #expect(settings.isEnabled)
            #expect(settings.cornerRadius == .standard)
            #expect(settings.isDockColored)
            #expect(settings.isDockEdgeSolid)
            #expect(!settings.isIconHidden)
            #expect(!settings.isHideIconAlertSuppressed)
        }
    }

    /// Users keep the settings earlier versions saved.
    @Test func readsSettingsSavedByEarlierVersions() throws {
        try withTemporaryDefaults { defaults in
            defaults.set(false, forKey: "nightbarEnabled")
            defaults.set("high", forKey: "cornerRadius")
            defaults.set(true, forKey: "iconHidden")
            defaults.set(true, forKey: "hideIconAlertSuppressed")

            let settings = NightbarSettings(defaults: defaults)

            #expect(!settings.isEnabled)
            #expect(settings.cornerRadius == .high)
            #expect(settings.isIconHidden)
            #expect(settings.isHideIconAlertSuppressed)
        }
    }

    @Test func savesSettingsWhereEarlierVersionsDid() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)

            settings.isEnabled = false
            settings.cornerRadius = .mid
            settings.isDockColored = false
            settings.isDockEdgeSolid = false
            settings.isIconHidden = true
            settings.isHideIconAlertSuppressed = true

            #expect(defaults.object(forKey: "dockEdgeSolid") as? Bool == false)
            #expect(defaults.object(forKey: "nightbarEnabled") as? Bool == false)
            #expect(defaults.string(forKey: "cornerRadius") == "mid")
            #expect(defaults.object(forKey: "dockColored") as? Bool == false)
            #expect(defaults.bool(forKey: "iconHidden"))
            #expect(defaults.bool(forKey: "hideIconAlertSuppressed"))
        }
    }

    @Test func savedSettingsLastBeyondTheSettings() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)
            settings.isEnabled = false
            settings.cornerRadius = .low
            settings.isDockColored = false
            settings.isIconHidden = true

            let readBack = NightbarSettings(defaults: defaults)

            #expect(!readBack.isEnabled)
            #expect(readBack.cornerRadius == .low)
            #expect(!readBack.isDockColored)
            #expect(readBack.isIconHidden)
        }
    }

    /// How macOS draws the menu bar is read again at each launch, so it is not saved.
    @Test func menuBarAppearanceIsNotSaved() throws {
        try withTemporaryDefaults { defaults in
            NightbarSettings(defaults: defaults).menuBarAppearance = .light

            #expect(NightbarSettings(defaults: defaults).menuBarAppearance == .dark)
        }
    }

    /// The overlay hears of each change it redraws the menu bar for, and of no other.
    @Test func tellsOfChangesTheOverlayRedrawsFor() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)
            var changes: [NightbarSettings.Change] = []
            settings.onChange = { changes.append($0) }

            settings.isEnabled = false
            settings.cornerRadius = .high
            settings.setColors(MenuBarColors(background: .white, text: nil), for: .light)
            settings.menuBarAppearance = .light
            settings.isTransparencyReduced.toggle()
            settings.isDockColored = false
            settings.isDockEdgeSolid = false
            settings.isIconHidden = true
            settings.isHideIconAlertSuppressed = true

            #expect(
                changes == [
                    .isEnabled, .cornerRadius, .colors, .menuBarAppearance, .isTransparencyReduced, .isDockColored,
                    .isDockEdgeSolid,
                ])
        }
    }

    /// Choosing the corner radius the menu bar already has rebuilds the overlays, as it always did.
    @Test func tellsOfSettingsSetToTheirOwnValue() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)
            var changes: [NightbarSettings.Change] = []
            settings.onChange = { changes.append($0) }

            settings.cornerRadius = settings.cornerRadius

            #expect(changes == [.cornerRadius])
        }
    }
}

/// Runs the test with user defaults of its own, which it removes once the test is done.
func withTemporaryDefaults(_ test: (UserDefaults) throws -> Void) throws {
    let suiteName = "NightbarCoreTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suiteName))
    defer { defaults.removePersistentDomain(forName: suiteName) }
    try test(defaults)
}
