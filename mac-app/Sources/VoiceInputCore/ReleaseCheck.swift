import Foundation

public struct ReleaseUpdate: Equatable, Sendable {
    public let version: String
    public let url: URL
    public let size: Int64
    public let sha256: String

    public init(version: String, url: URL, size: Int64, sha256: String) {
        self.version = version
        self.url = url
        self.size = size
        self.sha256 = sha256
    }
}

public struct ReleaseNote: Equatable, Sendable {
    public let version: String
    public let body: String

    public init(version: String, body: String) {
        self.version = version
        self.body = body
    }
}

public enum ReleaseCheck: Equatable, Sendable {
    case current
    case available(String)
    case ahead
    case invalidVersion
    case rateLimited
    case unavailable

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let body: String?
        let published_at: String?

        var version: String {
            tag_name.hasPrefix("v") || tag_name.hasPrefix("V") ? String(tag_name.dropFirst()) : tag_name
        }
    }

    private struct Assets: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: String?
            let size: Int64?
            let digest: String?
        }
        let assets: [Asset]
    }

    public static func latest(for currentVersion: String?) async -> Self {
        await lookup(for: currentVersion).result
    }

    public static func lookup(for currentVersion: String?) async -> (result: ReleaseCheck, update: ReleaseUpdate?) {
        do {
            let (status, data) = try await fetch("/latest")
            return lookup(currentVersion: currentVersion, status: status, data: data)
        } catch {
            return (.unavailable, nil)
        }
    }

    public static func history() async throws -> [ReleaseNote] {
        let (status, data) = try await fetch("")
        guard status == 200 else { throw URLError(.badServerResponse) }
        return try history(data: data)
    }

    public static func history(data: Data) throws -> [ReleaseNote] {
        try JSONDecoder().decode([Release].self, from: data)
            .filter { !$0.draft && !$0.prerelease && components($0.version) != nil }
            .sorted { ($0.published_at ?? "") > ($1.published_at ?? "") }
            .prefix(3)
            .map { ReleaseNote(version: $0.version, body: String(($0.body ?? "").prefix(2_000))) }
    }

    private static func fetch(_ suffix: String) async throws -> (Int, Data) {
        let url = URL(string: "https://api.github.com/repos/Panghu98/VoiceInput/releases" + suffix)!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("VoiceInput-macOS", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 403 && http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
            return (429, data)
        }
        return (http.statusCode, data)
    }

    public static func evaluate(currentVersion: String?, status: Int, data: Data) -> Self {
        lookup(currentVersion: currentVersion, status: status, data: data).result
    }

    public static func lookup(currentVersion: String?, status: Int, data: Data) -> (result: ReleaseCheck, update: ReleaseUpdate?) {
        if status == 429 { return (.rateLimited, nil) }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.draft, !release.prerelease else { return (.unavailable, nil) }
        let version = release.version
        guard let currentVersion, let local = components(currentVersion),
              let remote = components(version) else { return (.invalidVersion, nil) }
        if remote == local { return (.current, nil) }
        guard local.lexicographicallyPrecedes(remote) else { return (.ahead, nil) }
        return (.available(version), download(for: release, data: data))
    }

    // A missing or malformed DMG must not hide a newer release from the user.
    private static func download(for release: Release, data: Data) -> ReleaseUpdate? {
        let name = "VoiceInput-\(release.version)-macOS.dmg"
        let expected = "https://github.com/Panghu98/VoiceInput/releases/download/\(release.tag_name)/\(name)"
        guard let assets = try? JSONDecoder().decode(Assets.self, from: data) else { return nil }
        let matches = assets.assets.filter { $0.name == name }
        guard matches.count == 1, let asset = matches.first,
              asset.browser_download_url == expected, let url = URL(string: expected),
              let size = asset.size, (1...128 * 1_024 * 1_024).contains(size),
              let digest = asset.digest, digest.hasPrefix("sha256:") else { return nil }
        let hex = digest.dropFirst("sha256:".count)
        guard hex.utf8.count == 64, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return ReleaseUpdate(version: release.version, url: url, size: size, sha256: hex.lowercased())
    }

    public static func isNewer(_ version: String, than current: String) -> Bool {
        guard let local = components(current), let remote = components(version) else { return false }
        return local.lexicographicallyPrecedes(remote)
    }

    // GitHub release tags use the same three numeric fields as CFBundleShortVersionString.
    private static func components(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3 else { return nil }
        let numbers = parts.compactMap { part -> Int? in
            guard part.utf8.allSatisfy({ (48...57).contains($0) }) else { return nil }
            return Int(part)
        }
        return numbers.count == 3 ? numbers : nil
    }
}
