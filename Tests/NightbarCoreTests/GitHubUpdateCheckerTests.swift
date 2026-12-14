import Foundation
import Testing

@testable import NightbarCore

struct GitHubUpdateCheckerTests {
    private static let releaseJSON = releaseJSON(tag: "v0.2.0")
    private static let latest = release(tag: "v0.2.0")

    /// A release's JSON as GitHub sends it, with a `Nightbar.zip` unless `asset` names another file.
    private static func releaseJSON(tag: String, asset: String = "Nightbar.zip") -> String {
        """
        {"tag_name":"\(tag)","html_url":"https://github.com/philfreshman/nightbar/releases/tag/\(tag)",\
        "assets":[{"name":"\(asset)","browser_download_url":\
        "https://github.com/philfreshman/nightbar/releases/download/\(tag)/\(asset)"}]}
        """
    }

    /// The release `releaseJSON(tag:)` describes.
    private static func release(tag: String) -> Release {
        Release(
            version: AppVersion(tag)!,
            pageURL: URL(string: "https://github.com/philfreshman/nightbar/releases/tag/\(tag)")!,
            downloadURL: URL(string: "https://github.com/philfreshman/nightbar/releases/download/\(tag)/Nightbar.zip")!
        )
    }

    /// GitHub's list of recent releases, newest first.
    private static func releasesJSON(_ releases: [String]) -> String {
        "[" + releases.joined(separator: ",") + "]"
    }

    private func checker(json: String = releaseJSON, status: Int = 200) -> GitHubUpdateChecker {
        GitHubUpdateChecker { request in
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }
    }

    @Test func offersANewerRelease() async throws {
        let result = try await checker().checkForUpdate(current: AppVersion("0.1.0"), includingBetas: false)

        #expect(result == .updateAvailable(Self.latest))
    }

    @Test(arguments: ["0.2.0", "0.3.0"])
    func isUpToDateOnTheSameOrALaterVersion(current: String) async throws {
        let result = try await checker().checkForUpdate(current: AppVersion(current), includingBetas: false)

        #expect(result == .upToDate(latest: Self.latest))
    }

    @Test func offersTheReleaseWhenTheCurrentVersionIsUnknown() async throws {
        let result = try await checker().checkForUpdate(current: nil, includingBetas: false)

        #expect(result == .updateAvailable(Self.latest))
    }

    @Test func failsWhenTheReleaseHasNoZip() async {
        let json = Self.releaseJSON.replacingOccurrences(of: "\"Nightbar.zip\"", with: "\"Other.zip\"")

        await #expect(throws: UpdateError.missingDownload) {
            try await checker(json: json).checkForUpdate(current: nil, includingBetas: false)
        }
    }

    @Test func failsWhenTheTagIsNotAVersion() async {
        let json = Self.releaseJSON.replacingOccurrences(of: "\"v0.2.0\"", with: "\"nightly\"")

        await #expect(throws: UpdateError.invalidVersionTag("nightly")) {
            try await checker(json: json).checkForUpdate(current: nil, includingBetas: false)
        }
    }

    @Test func failsOnAnUnreadableResponse() async {
        await #expect(throws: UpdateError.unreadableResponse) {
            try await checker(json: "<html>").checkForUpdate(current: nil, includingBetas: false)
        }
    }

    @Test(arguments: [403, 500])
    func failsWhenGitHubAnswersWithAnError(status: Int) async {
        await #expect(throws: UpdateError.gitHubUnavailable(statusCode: status)) {
            try await checker(status: status).checkForUpdate(current: nil, includingBetas: false)
        }
    }

    @Test func explainsRateLimitsDifferentlyFromOtherErrors() {
        let rateLimited = UpdateError.gitHubUnavailable(statusCode: 403).errorDescription
        let serverError = UpdateError.gitHubUnavailable(statusCode: 500).errorDescription

        #expect(rateLimited != serverError)
        #expect(serverError?.contains("500") == true)
    }

    @Test func offersTheNewestBetaWhenBetasAreIncluded() async throws {
        let json = Self.releasesJSON([
            Self.releaseJSON(tag: "v1.1.0-beta.2"), Self.releaseJSON(tag: "v1.1.0-beta.1"),
            Self.releaseJSON(tag: "v1.0.1"),
        ])

        let result = try await checker(json: json).checkForUpdate(current: AppVersion("1.0.1"), includingBetas: true)

        #expect(result == .updateAvailable(Self.release(tag: "v1.1.0-beta.2")))
    }

    @Test func offersTheFinalReleaseOverItsBetas() async throws {
        let json = Self.releasesJSON([Self.releaseJSON(tag: "v1.1.0-beta.2"), Self.releaseJSON(tag: "v1.1.0")])

        let result = try await checker(json: json).checkForUpdate(
            current: AppVersion("1.1.0-beta.2"), includingBetas: true)

        #expect(result == .updateAvailable(Self.release(tag: "v1.1.0")))
    }

    @Test func skipsReleasesWithoutAVersionOrAZip() async throws {
        let json = Self.releasesJSON([
            Self.releaseJSON(tag: "nightly"), Self.releaseJSON(tag: "v2.0.0-beta.1", asset: "Other.zip"),
            Self.releaseJSON(tag: "v1.1.0-beta.1"),
        ])

        let result = try await checker(json: json).checkForUpdate(current: AppVersion("1.0.0"), includingBetas: true)

        #expect(result == .updateAvailable(Self.release(tag: "v1.1.0-beta.1")))
    }

    @Test func failsWhenNoRecentReleaseCanBeInstalled() async {
        await #expect(throws: UpdateError.missingDownload) {
            try await checker(json: "[]").checkForUpdate(current: nil, includingBetas: true)
        }
    }

    @Test(arguments: [(false, NightbarLinks.latestReleaseAPI), (true, NightbarLinks.recentReleasesAPI)])
    func asksGitHubForTheReleasesTheChannelNeeds(includingBetas: Bool, url: URL) async throws {
        let sent = SentRequests()
        let json = includingBetas ? Self.releasesJSON([Self.releaseJSON]) : Self.releaseJSON
        let checker = GitHubUpdateChecker { request in
            sent.append(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(json.utf8), response)
        }

        _ = try await checker.checkForUpdate(current: nil, includingBetas: includingBetas)

        #expect(sent.all.map(\.url) == [url])
    }

    @Test func asksGitHubForTheLatestReleaseAsJSON() async throws {
        let sent = SentRequests()
        let checker = GitHubUpdateChecker { request in
            sent.append(request)
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (Data(Self.releaseJSON.utf8), response)
        }

        _ = try await checker.checkForUpdate(current: nil, includingBetas: false)

        let request = try #require(sent.all.first)
        #expect(sent.all.count == 1)
        #expect(request.url == NightbarLinks.latestReleaseAPI)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/vnd.github+json")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Nightbar")
    }
}

/// Keeps the requests a fake fetch received, so a test can look at them afterwards.
/// `@unchecked Sendable` is safe because the lock guards every read and write of `requests`;
/// `Mutex` would check this for us but needs macOS 15.
private final class SentRequests: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []

    var all: [URLRequest] {
        lock.withLock { requests }
    }

    func append(_ request: URLRequest) {
        lock.withLock { requests.append(request) }
    }
}
