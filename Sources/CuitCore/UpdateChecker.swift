import Foundation

public struct SemVer: Comparable, Equatable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int

    public init(_ major: Int, _ minor: Int, _ patch: Int) {
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    public init?(_ string: String) {
        let trimmed = string.hasPrefix("v") ? String(string.dropFirst()) : string
        let parts = trimmed.split(separator: ".").prefix(3)
        guard parts.count >= 2 else { return nil }
        let nums = parts.compactMap { Int($0.prefix(while: { $0.isNumber })) }
        guard nums.count == parts.count else { return nil }
        self.major = nums[0]
        self.minor = nums[1]
        self.patch = nums.count > 2 ? nums[2] : 0
    }

    public var description: String { "\(major).\(minor).\(patch)" }

    public static func < (lhs: SemVer, rhs: SemVer) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

public struct ReleaseInfo: Equatable, Sendable {
    public let tag: String
    public let version: SemVer
    public let htmlURL: URL
    public let publishedAt: Date?

    public init(tag: String, version: SemVer, htmlURL: URL, publishedAt: Date?) {
        self.tag = tag
        self.version = version
        self.htmlURL = htmlURL
        self.publishedAt = publishedAt
    }
}

public struct UpdateResult: Equatable, Sendable {
    public let current: SemVer
    public let latest: ReleaseInfo
    public var isUpdateAvailable: Bool { latest.version > current }

    public init(current: SemVer, latest: ReleaseInfo) {
        self.current = current
        self.latest = latest
    }
}

public protocol ReleaseFetcher: Sendable {
    func fetchLatest() async throws -> ReleaseInfo
}

public struct GitHubReleaseFetcher: ReleaseFetcher {
    public let owner: String
    public let repo: String
    public let session: URLSession

    public init(owner: String = "sliday", repo: String = "cuit", session: URLSession = .shared) {
        self.owner = owner
        self.repo = repo
        self.session = session
    }

    public func fetchLatest() async throws -> ReleaseInfo {
        let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest")!
        var req = URLRequest(url: url)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("cuit-update-checker", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: req)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw NSError(domain: "cuit.update", code: http.statusCode)
        }
        return try Self.parse(data: data)
    }

    public static func parse(data: Data) throws -> ReleaseInfo {
        struct Payload: Decodable {
            let tag_name: String
            let html_url: String
            let published_at: String?
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        guard let version = SemVer(payload.tag_name) else {
            throw NSError(domain: "cuit.update", code: -1)
        }
        let url = URL(string: payload.html_url) ?? URL(string: "https://github.com")!
        let formatter = ISO8601DateFormatter()
        return ReleaseInfo(
            tag: payload.tag_name,
            version: version,
            htmlURL: url,
            publishedAt: payload.published_at.flatMap { formatter.date(from: $0) }
        )
    }
}

public final class UpdateChecker: @unchecked Sendable {
    private let fetcher: ReleaseFetcher
    private let currentVersion: SemVer

    public init(fetcher: ReleaseFetcher, currentVersion: SemVer) {
        self.fetcher = fetcher
        self.currentVersion = currentVersion
    }

    public func check() async throws -> UpdateResult {
        let latest = try await fetcher.fetchLatest()
        return UpdateResult(current: currentVersion, latest: latest)
    }
}
