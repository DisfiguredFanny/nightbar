import Testing

@testable import NightbarCore

@MainActor
struct SiblingAppsTests {
    @Test func theStableAppQuitsTheBeta() {
        #expect(SiblingApps.others(than: "local.nightbar.Nightbar") == ["local.nightbar.Nightbar.beta"])
    }

    @Test func theBetaQuitsTheStableApp() {
        #expect(SiblingApps.others(than: "local.nightbar.Nightbar.beta") == ["local.nightbar.Nightbar"])
    }

    @Test func outsideAnAppBundleNothingIsQuit() {
        #expect(SiblingApps.others(than: nil).isEmpty)
    }

    @Test func anUnknownBundleQuitsNothing() {
        #expect(SiblingApps.others(than: "com.example.Other").isEmpty)
    }
}
