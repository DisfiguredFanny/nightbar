import Foundation

/// Checks for updates by asking the GitHub API for Nightbar's latest release, or with betas for its newest one.
struct GitHubUpdateChecker {
    typealias Fetch = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// The release asset that holds the zipped app.
    static let assetName = "Nightbar.zip"

    private let fetch: Fetch

    /// `fetch` sends the request; tests pass a fake one instead of the network.
    init(fetch: @escaping Fetch = { try await URLSession.shared.data(for: $0) }) {
        self.fetch = fetch
    }

    /// A request for `url`, with the headers GitHub asks API clients to send.
    private static func request(for url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Nightbar", forHTTPHeaderField: "User-Agent")
        return request
    }

    /// GitHub's latest release, which is never a beta: GitHub leaves pre-releases out of it.
    private func latestRelease() async throws -> Release {
        let data = try await data(from: NightbarLinks.latestReleaseAPI)
        guard let payload = try? JSONDecoder().decode(GitHubRelease.self, from: data) else {
            throw UpdateError.unreadableResponse
        }
        return try Self.release(from: payload)
    }

    /// The highest version among GitHub's recent releases, betas included. Releases that are not
    /// a version or have no zip are skipped, so one odd release does not stop the others.
    private func newestRelease() async throws -> Release {
        let data = try await data(from: NightbarLinks.recentReleasesAPI)
        guard let payloads = try? JSONDecoder().decode([GitHubRelease].self, from: data) else {
            throw UpdateError.unreadableResponse
        }
        guard let newest = payloads.compactMap({ try? Self.release(from: $0) }).max(by: { $0.version < $1.version })
        else { throw UpdateError.missingDownload }
        return newest
    }

    private func data(from url: URL) async throws -> Data {
        let (data, response) = try await fetch(Self.request(for: url))
        try Self.checkStatus(of: response)
        return data
    }

    private static func checkStatus(of response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw UpdateError.unreadableResponse }
        guard (200...299).contains(http.statusCode) else {
            throw UpdateError.gitHubUnavailable(statusCode: http.statusCode)
        }
    }

    private static func release(from payload: GitHubRelease) throws -> Release {
        guard let version = AppVersion(payload.tagName) else {
            throw UpdateError.invalidVersionTag(payload.tagName)
        }
        guard let asset = payload.assets.first(where: { $0.name == assetName }) else {
            throw UpdateError.missingDownload
        }
        return Release(version: version, pageURL: payload.htmlURL, downloadURL: asset.downloadURL)
    }
}

extension GitHubUpdateChecker: UpdateChecking {
    func checkForUpdate(current: AppVersion?, includingBetas: Bool) async throws -> UpdateCheckResult {
        let latest = try await includingBetas ? newestRelease() : latestRelease()
        guard let current, current >= latest.version else { return .updateAvailable(latest) }
        return .upToDate(latest: latest)
    }
}

/// The parts of GitHub's release JSON that Nightbar reads.
private struct GitHubRelease: Decodable {
    let tagName: String
    let htmlURL: URL
    let assets: [Asset]

    struct Asset: Decodable {
        let name: String
        let downloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case downloadURL = "browser_download_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case assets
    }
}
