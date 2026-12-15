import AppKit
import Testing

@testable import NightbarCore

struct MenuBarColoursTests {
    @Test func keepsChannelsBetweenZeroAndOne() {
        #expect(RGBColour(red: 1.2, green: -0.1, blue: .nan) == RGBColour(red: 1, green: 0, blue: 0))
    }

    @Test func standardIsBlackWithWhiteText() {
        #expect(MenuBarColours.standard.background == .black)
        #expect(MenuBarColours.standard.effectiveText == .white)
    }

    @Test(arguments: [
        (RGBColour(red: 1, green: 1, blue: 0), RGBColour.black),
        (RGBColour(red: 0, green: 0, blue: 0.5), .white),
        (.black, .white),
        (.white, .black),
        (RGBColour(red: 0.45, green: 0.45, blue: 0.45), .white),
        (RGBColour(red: 0.47, green: 0.47, blue: 0.47), .black),
    ])
    func automaticTextStandsOutMore(background: RGBColour, text: RGBColour) {
        #expect(MenuBarColours(background: background, text: nil).effectiveText == text)
    }

    /// The contrast ratios of black and of white against any colour multiply to 21, so the
    /// higher one is at least √21, above the 4.5 WCAG asks of text.
    @Test(arguments: [
        RGBColour(red: 0.46, green: 0.46, blue: 0.46),
        RGBColour(red: 1, green: 0, blue: 0),
        RGBColour(red: 0, green: 1, blue: 0),
        RGBColour(red: 0, green: 0, blue: 1),
        RGBColour(red: 0.2, green: 0.4, blue: 0.8),
        RGBColour(red: 0.95, green: 0.85, blue: 0.4),
    ])
    func automaticTextIsReadable(background: RGBColour) {
        let text = MenuBarColours(background: background, text: nil).effectiveText

        #expect(text.contrastRatio(to: background) >= 21.0.squareRoot())
    }

    @Test func chosenTextWins() {
        let text = RGBColour(red: 0.1, green: 0.2, blue: 0.3)

        #expect(MenuBarColours(background: .black, text: text).effectiveText == text)
    }

    @Test func savedChannelsStayBetweenZeroAndOne() throws {
        let saved = Data(#"{"background":{"red":2,"green":0.5,"blue":-1}}"#.utf8)

        let colours = try JSONDecoder().decode(MenuBarColours.self, from: saved)

        #expect(colours == MenuBarColours(background: RGBColour(red: 1, green: 0.5, blue: 0), text: nil))
    }

    /// The standard colours draw exactly as before, whatever the screen's colour profile.
    @Test(arguments: [NSColorSpace.sRGB, .displayP3, .adobeRGB1998])
    func standardColoursDrawInBlackAndWhite(colourSpace: NSColorSpace) {
        #expect(MenuBarColours.standard.palette(in: colourSpace) == .blackAndWhite)
    }

    @Test func paletteTakesTheScreensColourSpace() {
        let red = MenuBarColours(background: RGBColour(red: 1, green: 0, blue: 0), text: .white)

        let palette = red.palette(in: .displayP3)

        #expect(palette.background.x < 1)
        #expect(palette.background.y > 0)
        #expect(palette.text == .one)
    }
}

@MainActor
struct SavedMenuBarColoursTests {
    @Test func darkAndLightMenuBarsHaveTheirOwnColours() throws {
        try withDefaults { defaults in
            let dark = MenuBarColours(background: RGBColour(red: 0.2, green: 0.4, blue: 0.8), text: .white)
            defaults.set(try JSONEncoder().encode(dark), forKey: "menuBarColours.dark")

            let overlay = MenuBarOverlay(defaults: defaults)

            #expect(overlay.colours(forDark: true) == dark)
            #expect(overlay.colours(forDark: false) == .standard)
        }
    }

    @Test func savedColoursLastBeyondTheOverlay() throws {
        try withDefaults { defaults in
            let light = MenuBarColours(background: .white, text: nil)

            MenuBarOverlay(defaults: defaults).setColours(light, forDark: false)

            #expect(MenuBarOverlay(defaults: defaults).colours(forDark: false) == light)
        }
    }

    @Test func unreadableColoursAreStandard() throws {
        try withDefaults { defaults in
            defaults.set(Data("not JSON".utf8), forKey: "menuBarColours.dark")

            #expect(MenuBarOverlay(defaults: defaults).colours(forDark: true) == .standard)
        }
    }

    private func withDefaults(_ test: (UserDefaults) throws -> Void) throws {
        let suiteName = "SavedMenuBarColoursTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try test(defaults)
    }
}

/// A class, so it can remove its user defaults once a test is done.
@MainActor
final class MenuBarColoursModelTests {
    private let blue = RGBColour(red: 0.2, green: 0.4, blue: 0.8)
    private let yellow = RGBColour(red: 1, green: 1, blue: 0)
    private let overlay: MenuBarOverlay
    private let defaults: UserDefaults
    private let suiteName = "MenuBarColoursModelTests.\(UUID().uuidString)"

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        overlay = MenuBarOverlay(defaults: defaults)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func savesEachAppearanceOnItsOwn() {
        let model = MenuBarColoursModel(overlay: overlay)

        model.setBackground(yellow, for: .light)
        model.setTextAutomatic(false, for: .dark)
        model.setText(blue, for: .dark)

        #expect(overlay.colours(forDark: false) == MenuBarColours(background: yellow, text: nil))
        #expect(overlay.colours(forDark: true) == MenuBarColours(background: .black, text: blue))
    }

    /// Picking the text colour starts from the black or white shown, and the text colour can't
    /// change while it is automatic.
    @Test func pickedTextStartsFromTheAutomaticOne() {
        let model = MenuBarColoursModel(overlay: overlay)
        model.setBackground(yellow, for: .light)

        model.setText(.white, for: .light)
        #expect(model.colours(for: .light).text == nil)

        model.setTextAutomatic(false, for: .light)
        #expect(model.colours(for: .light).text == .black)
    }

    @Test func resetReturnsToBlackWithWhiteText() {
        let model = MenuBarColoursModel(overlay: overlay)
        model.setBackground(blue, for: .dark)

        model.reset(.dark)

        #expect(overlay.colours(forDark: true) == .standard)
    }

    @Test func followsTheMenuBarMacOSDraws() {
        let model = MenuBarColoursModel(overlay: overlay)

        overlay.isMenuBarDark = false

        #expect(model.currentAppearance == .light)
    }
}
