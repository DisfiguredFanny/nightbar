import Foundation

/// A version number such as `0.2.0` or the beta `1.1.0-beta.2`, as used in Nightbar's release tags
/// (`v0.2.0`, `v1.1.0-beta.2`) and its Info.plist.
struct AppVersion: Sendable {
    let components: [Int]

    /// The beta's number, such as 2 in `1.1.0-beta.2`, or nil for a final release.
    let betaNumber: Int?

    private static let betaMarker = "-beta."

    /// Reads `1.2.3`, `v1.2.3` or `1.2.3-beta.4`. Returns nil when the text is not a dotted list of numbers,
    /// optionally followed by `-beta.` and a beta number from 1 up.
    init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let (release, beta) = Self.splitBeta(trimmed)
        guard let numbers = Self.numbers(in: release) else { return nil }
        if let beta {
            guard let number = Int(beta), number >= 1 else { return nil }
            betaNumber = number
        } else {
            betaNumber = nil
        }
        components = numbers
    }

    /// True for a beta, such as `1.1.0-beta.2`.
    var isBeta: Bool { betaNumber != nil }

    /// The version of the running app, or nil when it runs outside an app bundle (for example via `swift run`).
    static var current: Self? {
        Bundle.main.infoDictionary.flatMap(Self.init(infoDictionary:))
    }

    /// The version an app's Info.plist gives. `CFBundleShortVersionString` holds only numbers, as Apple asks,
    /// so a beta's full version is in `NightbarVersion`; apps built before that key existed have only the first.
    init?(infoDictionary info: [String: Any]) {
        guard let text = (info["NightbarVersion"] ?? info["CFBundleShortVersionString"]) as? String else { return nil }
        self.init(text)
    }

    /// Splits `1.2.3-beta.4` into `1.2.3` and `4`. Text without the beta marker comes back whole.
    private static func splitBeta(_ text: String) -> (release: Substring, beta: Substring?) {
        guard let marker = text.range(of: betaMarker) else { return (text[...], nil) }
        return (text[..<marker.lowerBound], text[marker.upperBound...])
    }

    private static func numbers(in text: Substring) -> [Int]? {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { Int($0) }
        guard !numbers.isEmpty, numbers.count == parts.count, numbers.allSatisfy({ $0 >= 0 }) else { return nil }
        return numbers
    }

    private func padded(to other: Self) -> [Int] {
        components + Array(repeating: 0, count: max(0, other.components.count - components.count))
    }
}

extension AppVersion: Comparable {
    /// Missing trailing parts count as zero, so `1.2` equals `1.2.0`.
    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        lhs.padded(to: rhs) == rhs.padded(to: lhs) && lhs.betaNumber == rhs.betaNumber
    }

    /// Betas come before their final release, in the order of their numbers:
    /// `1.1.0-beta.1` < `1.1.0-beta.2` < `1.1.0`.
    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        let left = lhs.padded(to: rhs)
        let right = rhs.padded(to: lhs)
        guard left == right else { return left.lexicographicallyPrecedes(right) }
        switch (lhs.betaNumber, rhs.betaNumber) {
        case (let leftBeta?, let rightBeta?): return leftBeta < rightBeta
        case (.some, nil): return true
        case (nil, _): return false
        }
    }
}

extension AppVersion: CustomStringConvertible {
    var description: String {
        let release = components.map(String.init).joined(separator: ".")
        return betaNumber.map { "\(release)\(Self.betaMarker)\($0)" } ?? release
    }
}
