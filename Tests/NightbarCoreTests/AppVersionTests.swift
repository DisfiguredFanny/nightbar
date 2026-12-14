import Testing

@testable import NightbarCore

struct AppVersionTests {
    @Test(arguments: ["0.2.0", "v0.2.0"])
    func readsVersionsWithAndWithoutLeadingV(text: String) {
        #expect(AppVersion(text)?.components == [0, 2, 0])
    }

    @Test(arguments: ["1.1.0-beta.2", "v1.1.0-beta.2"])
    func readsBetas(text: String) {
        let version = AppVersion(text)

        #expect(version?.components == [1, 1, 0])
        #expect(version?.betaNumber == 2)
        #expect(version?.isBeta == true)
    }

    @Test func finalReleasesAreNotBetas() {
        #expect(AppVersion("1.1.0")?.isBeta == false)
    }

    @Test(arguments: [
        "", "v", "1..2", "abc", "1.-2", "1.2.", "1.2.x",
        "1.1.0-beta.", "1.1.0-beta.0", "1.1.0-beta.x", "1.1.0-beta.1.2", "-beta.1", "1.1.0-rc.1",
    ])
    func rejectsTextThatIsNotAVersion(text: String) {
        #expect(AppVersion(text) == nil)
    }

    @Test func comparesEachPartAsANumber() throws {
        #expect(try #require(AppVersion("0.2.0")) < #require(AppVersion("0.10.0")))
        #expect(try #require(AppVersion("0.1.2")) < #require(AppVersion("0.2.0")))
        // swiftlint:disable:next identical_operands - checks on purpose that a version is not less than itself
        #expect(try !(#require(AppVersion("1.0.0")) < #require(AppVersion("1.0.0"))))
    }

    @Test func treatsMissingPartsAsZero() throws {
        #expect(try #require(AppVersion("1.2")) == #require(AppVersion("1.2.0")))
        #expect(try #require(AppVersion("1.2")) < #require(AppVersion("1.2.1")))
    }

    @Test func putsBetasBeforeTheirFinalReleaseInOrder() throws {
        let ordered = try ["1.0.1", "1.1.0-beta.1", "1.1.0-beta.2", "1.1.0-beta.10", "1.1.0", "1.1.1-beta.1"]
            .map { try #require(AppVersion($0)) }

        #expect(ordered == ordered.sorted())
        #expect(try #require(AppVersion("1.1-beta.1")) == #require(AppVersion("1.1.0-beta.1")))
        #expect(try #require(AppVersion("1.1.0-beta.1")) != #require(AppVersion("1.1.0")))
    }

    @Test(arguments: [("v1.2.3", "1.2.3"), ("v1.1.0-beta.2", "1.1.0-beta.2")])
    func describesItselfWithoutTheV(text: String, description: String) {
        #expect(AppVersion(text)?.description == description)
    }

    @Test func readsTheFullVersionFromInfoPlistBeforeTheShortOne() {
        let info = ["CFBundleShortVersionString": "1.1.0", "NightbarVersion": "1.1.0-beta.2"]

        #expect(AppVersion(infoDictionary: info)?.description == "1.1.0-beta.2")
    }

    @Test func readsTheShortVersionFromAnInfoPlistWithoutTheFullOne() {
        #expect(AppVersion(infoDictionary: ["CFBundleShortVersionString": "1.0.1"])?.description == "1.0.1")
        #expect(AppVersion(infoDictionary: [:]) == nil)
    }
}
