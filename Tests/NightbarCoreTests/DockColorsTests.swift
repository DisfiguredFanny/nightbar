import Foundation
import Testing

@testable import NightbarCore

struct DockColorsTests {
    private let blue = SRGBColor(red: 0.2, green: 0.4, blue: 0.8)

    @Test func standardTakesTheMenuBarsColorInFull() {
        #expect(DockColors.standard.effectiveColor(menuBarBackground: blue) == blue)
        #expect(DockColors.standard.opacity == 1)
        #expect(DockColors.standard.transparency == 0)
    }

    @Test func ownColorWins() {
        #expect(DockColors(color: .white, opacity: 1).effectiveColor(menuBarBackground: blue) == .white)
    }

    @Test func keepsOpacityBetweenZeroAndOne() {
        #expect(DockColors(color: nil, opacity: 1.5).opacity == 1)
        #expect(DockColors(color: nil, opacity: -0.5).opacity == 0)
        #expect(DockColors(color: nil, opacity: .nan).opacity == 1)
    }

    @Test func savedOpacityStaysBetweenZeroAndOne() throws {
        let saved = Data(#"{"opacity":3}"#.utf8)

        let colors = try JSONDecoder().decode(DockColors.self, from: saved)

        #expect(colors == DockColors(color: nil, opacity: 1))
    }

    @Test func savedColorsReadBack() throws {
        let colors = DockColors(color: blue, opacity: 0.25)

        let readBack = try JSONDecoder().decode(DockColors.self, from: JSONEncoder().encode(colors))

        #expect(readBack == colors)
    }
}

@MainActor
struct SavedDockColorsTests {
    @Test func newInstallTakesTheMenuBarsColor() throws {
        try withTemporaryDefaults { defaults in
            #expect(NightbarSettings(defaults: defaults).dockColors == .standard)
        }
    }

    @Test func savedDockColorsLastBeyondTheSettings() throws {
        try withTemporaryDefaults { defaults in
            let colors = DockColors(color: .white, opacity: 0.5)

            NightbarSettings(defaults: defaults).dockColors = colors

            #expect(NightbarSettings(defaults: defaults).dockColors == colors)
        }
    }

    @Test func unreadableDockColorsAreStandard() throws {
        try withTemporaryDefaults { defaults in
            defaults.set(Data("not JSON".utf8), forKey: "dockColors")

            #expect(NightbarSettings(defaults: defaults).dockColors == .standard)
        }
    }

    /// The Dock redraws when its colors change, and not when they are set to what they are.
    @Test func tellsOfNewDockColorsOnce() throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)
            var changes: [NightbarSettings.Change] = []
            settings.onChange = { changes.append($0) }

            settings.dockColors = DockColors(color: nil, opacity: 0.5)
            settings.dockColors = DockColors(color: nil, opacity: 0.5)

            #expect(changes == [.dockColors])
        }
    }
}

@MainActor
struct DockColorsModelTests {
    private let blue = SRGBColor(red: 0.2, green: 0.4, blue: 0.8)

    /// Runs the test with a model on settings of its own.
    private func withModel(_ test: (MenuBarColorsModel, NightbarSettings) -> Void) throws {
        try withTemporaryDefaults { defaults in
            let settings = NightbarSettings(defaults: defaults)
            test(MenuBarColorsModel(settings: settings, isDockAvailable: true), settings)
        }
    }

    /// Picking the Dock's own color starts from the menu bar color it shows, so the Dock keeps
    /// its look until the user picks another.
    @Test func ownColorStartsFromTheMenuBars() throws {
        try withModel { model, settings in
            settings.setColors(MenuBarColors(background: blue, text: nil), for: .dark)

            model.setDockMatchesMenuBar(false)

            #expect(settings.dockColors.color == blue)
            #expect(model.effectiveDockColor == blue)
        }
    }

    @Test func dockColorCannotChangeWhileItMatchesTheMenuBar() throws {
        try withModel { model, settings in
            model.setDockColor(.white)
            #expect(settings.dockColors.color == nil)

            model.setDockMatchesMenuBar(false)
            model.setDockColor(.white)
            #expect(settings.dockColors.color == .white)

            model.setDockMatchesMenuBar(true)
            #expect(settings.dockColors.color == nil)
        }
    }

    @Test func transparencyKeepsTheColor() throws {
        try withModel { model, settings in
            model.setDockMatchesMenuBar(false)
            model.setDockColor(.white)

            model.setDockTransparency(0.3)

            #expect(settings.dockColors.color == .white)
            #expect(abs(settings.dockColors.opacity - 0.7) < 0.0001)
        }
    }

    @Test func resetReturnsToTheMenuBarsColorInFull() throws {
        try withModel { model, settings in
            model.setDockMatchesMenuBar(false)
            model.setDockTransparency(0.5)

            model.resetDock()

            #expect(settings.dockColors == .standard)
        }
    }

    @Test func turnsColoringTheDockOnAndOff() throws {
        try withModel { model, settings in
            model.isDockColored = false

            #expect(!settings.isDockColored)
        }
    }
}
