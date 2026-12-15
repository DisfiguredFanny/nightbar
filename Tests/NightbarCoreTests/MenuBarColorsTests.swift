import AppKit
import Testing
import os

@testable import NightbarCore

struct MenuBarColorsTests {
    @Test func keepsChannelsBetweenZeroAndOne() {
        #expect(SRGBColor(red: 1.2, green: -0.1, blue: .nan) == SRGBColor(red: 1, green: 0, blue: 0))
    }

    @Test func standardIsBlackWithWhiteText() {
        #expect(MenuBarColors.standard.background == .black)
        #expect(MenuBarColors.standard.effectiveText == .white)
    }

    @Test(arguments: [
        (SRGBColor(red: 1, green: 1, blue: 0), SRGBColor.black),
        (SRGBColor(red: 0, green: 0, blue: 0.5), .white),
        (.black, .white),
        (.white, .black),
        (SRGBColor(red: 0.45, green: 0.45, blue: 0.45), .white),
        (SRGBColor(red: 0.47, green: 0.47, blue: 0.47), .black),
    ])
    func automaticTextStandsOutMore(background: SRGBColor, text: SRGBColor) {
        #expect(MenuBarColors(background: background, text: nil).effectiveText == text)
    }

    /// The contrast ratios of black and of white against any color multiply to 21, so the
    /// higher one is at least √21, above the 4.5 WCAG asks of text.
    @Test(arguments: [
        SRGBColor(red: 0.46, green: 0.46, blue: 0.46),
        SRGBColor(red: 1, green: 0, blue: 0),
        SRGBColor(red: 0, green: 1, blue: 0),
        SRGBColor(red: 0, green: 0, blue: 1),
        SRGBColor(red: 0.2, green: 0.4, blue: 0.8),
        SRGBColor(red: 0.95, green: 0.85, blue: 0.4),
    ])
    func automaticTextIsReadable(background: SRGBColor) {
        let text = MenuBarColors(background: background, text: nil).effectiveText

        #expect(text.contrastRatio(to: background) >= 21.0.squareRoot())
    }

    @Test func chosenTextWins() {
        let text = SRGBColor(red: 0.1, green: 0.2, blue: 0.3)

        #expect(MenuBarColors(background: .black, text: text).effectiveText == text)
    }

    @Test func savedChannelsStayBetweenZeroAndOne() throws {
        let saved = Data(#"{"background":{"red":2,"green":0.5,"blue":-1}}"#.utf8)

        let colors = try JSONDecoder().decode(MenuBarColors.self, from: saved)

        #expect(colors == MenuBarColors(background: SRGBColor(red: 1, green: 0.5, blue: 0), text: nil))
    }

    /// The standard colors draw exactly as before, whatever the screen's color profile.
    @Test(arguments: [NSColorSpace.sRGB, .displayP3, .adobeRGB1998])
    func standardColorsDrawInBlackAndWhite(colorSpace: NSColorSpace) {
        #expect(MenuBarColors.standard.palette(in: colorSpace) == .blackAndWhite)
    }

    @Test func paletteTakesTheScreensColorSpace() {
        let red = MenuBarColors(background: SRGBColor(red: 1, green: 0, blue: 0), text: .white)

        let palette = red.palette(in: .displayP3)

        #expect(palette.background.x < 1)
        #expect(palette.background.y > 0)
        #expect(palette.text == .one)
    }
}

@MainActor
struct SavedMenuBarColorsTests {
    @Test func darkAndLightMenuBarsHaveTheirOwnColors() throws {
        try withDefaults { defaults in
            let dark = MenuBarColors(background: SRGBColor(red: 0.2, green: 0.4, blue: 0.8), text: .white)
            defaults.set(try JSONEncoder().encode(dark), forKey: "menuBarColors.dark")

            let store = MenuBarColorsStore(defaults: defaults)

            #expect(store.colors(for: .dark) == dark)
            #expect(store.colors(for: .light) == .standard)
        }
    }

    @Test func savedColorsLastBeyondTheStore() throws {
        try withDefaults { defaults in
            let light = MenuBarColors(background: .white, text: nil)

            MenuBarColorsStore(defaults: defaults).setColors(light, for: .light)

            #expect(MenuBarColorsStore(defaults: defaults).colors(for: .light) == light)
        }
    }

    /// The overlay redraws the menu bar when it hears of new colors.
    @Test func tellsOfNewColors() throws {
        try withDefaults { defaults in
            let store = MenuBarColorsStore(defaults: defaults)
            let changes = OSAllocatedUnfairLock(initialState: 0)
            let observer = NotificationCenter.default.addObserver(
                forName: .menuBarColorsDidChange, object: store, queue: nil
            ) { _ in changes.withLock { $0 += 1 } }
            defer { NotificationCenter.default.removeObserver(observer) }

            store.setColors(MenuBarColors(background: .white, text: nil), for: .light)
            store.setColors(MenuBarColors(background: .white, text: nil), for: .light)

            #expect(changes.withLock { $0 } == 1)
        }
    }

    @Test func unreadableColorsAreStandard() throws {
        try withDefaults { defaults in
            defaults.set(Data("not JSON".utf8), forKey: "menuBarColors.dark")

            #expect(MenuBarColorsStore(defaults: defaults).colors(for: .dark) == .standard)
        }
    }

    private func withDefaults(_ test: (UserDefaults) throws -> Void) throws {
        let suiteName = "SavedMenuBarColorsTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        try test(defaults)
    }
}

/// A class, so it can remove its user defaults once a test is done.
@MainActor
final class MenuBarColorsModelTests {
    private let blue = SRGBColor(red: 0.2, green: 0.4, blue: 0.8)
    private let yellow = SRGBColor(red: 1, green: 1, blue: 0)
    private let store: MenuBarColorsStore
    private let overlay: MenuBarOverlay
    private let defaults: UserDefaults
    private let suiteName = "MenuBarColorsModelTests.\(UUID().uuidString)"

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        store = MenuBarColorsStore(defaults: defaults)
        overlay = MenuBarOverlay(defaults: defaults, colorStore: store)
    }

    isolated deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }

    @Test func savesEachAppearanceOnItsOwn() {
        let model = MenuBarColorsModel(overlay: overlay, colorStore: store)

        model.setBackground(yellow, for: .light)
        model.setTextAutomatic(false, for: .dark)
        model.setText(blue, for: .dark)

        #expect(store.colors(for: .light) == MenuBarColors(background: yellow, text: nil))
        #expect(store.colors(for: .dark) == MenuBarColors(background: .black, text: blue))
    }

    /// Picking the text color starts from the black or white shown, and the text color can't
    /// change while it is automatic.
    @Test func pickedTextStartsFromTheAutomaticOne() {
        let model = MenuBarColorsModel(overlay: overlay, colorStore: store)
        model.setBackground(yellow, for: .light)

        model.setText(.white, for: .light)
        #expect(model.colors(for: .light).text == nil)

        model.setTextAutomatic(false, for: .light)
        #expect(model.colors(for: .light).text == .black)
    }

    @Test func resetReturnsToBlackWithWhiteText() {
        let model = MenuBarColorsModel(overlay: overlay, colorStore: store)
        model.setBackground(blue, for: .dark)

        model.reset(.dark)

        #expect(store.colors(for: .dark) == .standard)
    }

    @Test func followsTheMenuBarMacOSDraws() {
        let model = MenuBarColorsModel(overlay: overlay, colorStore: store)

        overlay.isMenuBarDark = false

        #expect(model.currentAppearance == .light)
    }
}
