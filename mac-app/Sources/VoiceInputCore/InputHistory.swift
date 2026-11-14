import Foundation

public enum HistoryRetention: Int, CaseIterable, Identifiable, Sendable {
    case oneDay = 1
    case sevenDays = 7
    case thirtyDays = 30

    public var id: Int { rawValue }
    public var title: String { "\(rawValue) 天" }

    public func cutoff(at now: Date, calendar: Calendar = .autoupdatingCurrent) -> Date {
        calendar.date(byAdding: .day, value: 1 - rawValue, to: calendar.startOfDay(for: now))!
    }
}

public struct InputHistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var rewrittenText: String
    public var rawText: String
    public var removedTokens: [String]
    /// Nil for legacy records; never infer the mode from whether the text changed.
    public var writingMode: WritingMode?

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        rewrittenText: String,
        rawText: String,
        removedTokens: [String],
        writingMode: WritingMode? = nil
    ) {
        self.id = id
        self.timestamp = timestamp
        self.rewrittenText = rewrittenText
        self.rawText = rawText
        self.removedTokens = removedTokens
        self.writingMode = writingMode
    }

    public var isEmpty: Bool {
        rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum InputHistoryFilter: String, CaseIterable, Identifiable, Sendable {
    case all, rewrite, verbatim

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .all: "全部"
        case .rewrite: "轻量改写"
        case .verbatim: "原声"
        }
    }

    public func entries(in entries: [InputHistoryEntry], matching search: String = "") -> [InputHistoryEntry] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.filter { entry in
            let matchesMode = self == .all
                || (self == .rewrite && entry.writingMode == .rewrite)
                || (self == .verbatim && entry.writingMode == .verbatim)
            return matchesMode && (query.isEmpty
                || entry.rewrittenText.localizedCaseInsensitiveContains(query)
                || entry.rawText.localizedCaseInsensitiveContains(query))
        }
    }
}

public enum LegacySyntheticHistoryPolicy {
    public static func visibleEntries(_ entries: [InputHistoryEntry]) -> [InputHistoryEntry] {
        entries.filter { !isKnownSyntheticFixture($0) }
    }

    public static func isKnownSyntheticFixture(_ entry: InputHistoryEntry) -> Bool {
        let rewrittenText = entry.rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawText = entry.rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        return rewrittenText == "最终输入已经写入历史页面，并会按照完整本地历史设置决定是否保存在本机。"
            && rawText == "嗯，最终输入已经写入历史页面，然后呢，会按照完整本地历史设置决定是否保存在本机。"
    }
}

private struct InputHistoryFile: Codable, Equatable, Sendable {
    var version: Int
    var entries: [InputHistoryEntry]
}

public final class LocalInputHistoryStore: @unchecked Sendable {
    public let fileURL: URL
    public let maximumEntries: Int

    public init(
        fileURL: URL = LocalInputHistoryStore.productionFileURL,
        maximumEntries: Int = .max
    ) {
        self.fileURL = fileURL.standardizedFileURL
        self.maximumEntries = max(1, maximumEntries)
    }

    public static var productionFileURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return root
            .appendingPathComponent("VoiceInput", isDirectory: true)
            .appendingPathComponent("input-history.json", isDirectory: false)
    }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> LocalInputHistoryStore {
        guard
            let flagIndex = arguments.firstIndex(of: "--qa-history-file"),
            arguments.indices.contains(flagIndex + 1)
        else { return LocalInputHistoryStore() }

        let requestedURL = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
        let temporaryURL = FileManager.default.temporaryDirectory.standardizedFileURL
        guard requestedURL.path.hasPrefix(temporaryURL.path + "/") else {
            return LocalInputHistoryStore()
        }
        return LocalInputHistoryStore(fileURL: requestedURL)
    }

    public func load() throws -> [InputHistoryEntry] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        let history = try JSONDecoder().decode(InputHistoryFile.self, from: data)
        guard history.version == 1 else { throw LocalInputHistoryError.unsupportedVersion }
        return normalized(history.entries)
    }

    public func append(_ entry: InputHistoryEntry) throws {
        guard !entry.isEmpty else { throw LocalInputHistoryError.emptyEntry }
        var entries = try load()
        entries.removeAll { $0.id == entry.id }
        entries.append(entry)
        try save(entries)
    }

    public func remove(id: UUID) throws {
        var entries = try load()
        entries.removeAll { $0.id == id }
        try save(entries)
    }

    public func removeAll() throws {
        try save([])
    }

    @discardableResult
    public func prune(retention: HistoryRetention, now: Date = Date(),
                      calendar: Calendar = .autoupdatingCurrent) throws -> [InputHistoryEntry] {
        let entries = try load()
        let cutoff = retention.cutoff(at: now, calendar: calendar)
        let retained = entries.filter { $0.timestamp >= cutoff }
        if retained.count != entries.count { try save(retained) }
        return retained
    }

    private func save(_ entries: [InputHistoryEntry]) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(InputHistoryFile(version: 1, entries: normalized(entries)))
        try data.write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    private func normalized(_ entries: [InputHistoryEntry]) -> [InputHistoryEntry] {
        Array(
            entries
                .filter { !$0.isEmpty }
                .sorted { lhs, rhs in
                    if lhs.timestamp == rhs.timestamp { return lhs.id.uuidString > rhs.id.uuidString }
                    return lhs.timestamp > rhs.timestamp
                }
                .prefix(maximumEntries)
        )
    }
}

public enum LocalInputHistoryError: LocalizedError, Equatable {
    case unsupportedVersion
    case emptyEntry

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion: "历史文件版本不受支持"
        case .emptyEntry: "空结果不会写入历史"
        }
    }
}
