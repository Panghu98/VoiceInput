import Foundation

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
    }

    public static func latest(for currentVersion: String?) async -> Self {
        let url = URL(string: "https://api.github.com/repos/Panghu98/VoiceInput/releases/latest")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("VoiceInput-macOS", forHTTPHeaderField: "User-Agent")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")

        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            if http.statusCode == 403 && http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0" {
                return .rateLimited
            }
            return evaluate(currentVersion: currentVersion, status: http.statusCode, data: data)
        } catch {
            return .unavailable
        }
    }

    public static func evaluate(currentVersion: String?, status: Int, data: Data) -> Self {
        if status == 429 { return .rateLimited }
        guard status == 200, let release = try? JSONDecoder().decode(Release.self, from: data),
              !release.draft, !release.prerelease else { return .unavailable }
        let tag = release.tag_name
        let version = tag.hasPrefix("v") || tag.hasPrefix("V") ? String(tag.dropFirst()) : tag
        guard let currentVersion, let local = components(currentVersion),
              let remote = components(version) else { return .invalidVersion }
        if remote == local { return .current }
        return local.lexicographicallyPrecedes(remote) ? .available(version) : .ahead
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
