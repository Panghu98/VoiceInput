import Foundation

public enum DailyCharacterCountingPolicy {
    public static func characterCount(
        for finalText: String,
        isProductionCompletion: Bool
    ) -> Int? {
        guard isProductionCompletion else { return nil }
        guard !finalText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return finalText.count
    }
}

public enum DailyCharacterDay {
    public static func key(
        for date: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let components = gregorian.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    static func isValid(_ key: String) -> Bool {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false)
        guard
            parts.count == 3,
            parts[0].count == 4,
            parts[1].count == 2,
            parts[2].count == 2,
            let year = Int(parts[0]),
            let month = Int(parts[1]),
            let day = Int(parts[2])
        else { return false }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)) else {
            return false
        }
        let normalized = calendar.dateComponents([.year, .month, .day], from: date)
        return normalized.year == year && normalized.month == month && normalized.day == day
    }
}

public struct DailyStatisticsSnapshot: Equatable, Sendable {
    public let totalCharacters: Int
    public let timedCharacters: Int
    public let audioDurationSeconds: Double

    public static let zero = Self(totalCharacters: 0, timedCharacters: 0, audioDurationSeconds: 0)

    public init(totalCharacters: Int, timedCharacters: Int, audioDurationSeconds: Double) {
        self.totalCharacters = totalCharacters
        self.timedCharacters = timedCharacters
        self.audioDurationSeconds = audioDurationSeconds
    }

    public var averageCharactersPerMinute: Double? {
        guard isValid, timedCharacters > 0, audioDurationSeconds > 0 else { return nil }
        let average = Double(timedCharacters) / audioDurationSeconds * 60
        return average.isFinite ? average : nil
    }

    /// Missing or invalid duration contributes only to the total character count.
    public func adding(characterCount: Int, audioDurationSeconds: Double?) throws -> Self {
        guard characterCount > 0 else { throw DailyCharacterStatisticsStoreError.invalidCharacterCount }
        guard isValid else { throw DailyCharacterStatisticsStoreError.invalidStoredData }
        let (total, totalOverflowed) = totalCharacters.addingReportingOverflow(characterCount)
        guard !totalOverflowed else { throw DailyCharacterStatisticsStoreError.overflow }
        guard let duration = audioDurationSeconds, duration.isFinite, duration > 0 else {
            return Self(totalCharacters: total, timedCharacters: timedCharacters,
                        audioDurationSeconds: self.audioDurationSeconds)
        }
        let (timed, timedOverflowed) = timedCharacters.addingReportingOverflow(characterCount)
        let seconds = self.audioDurationSeconds + duration
        guard !timedOverflowed, seconds.isFinite else { throw DailyCharacterStatisticsStoreError.overflow }
        return Self(totalCharacters: total, timedCharacters: timed, audioDurationSeconds: seconds)
    }

    fileprivate var isValid: Bool {
        totalCharacters >= 0 && timedCharacters >= 0 && timedCharacters <= totalCharacters
            && audioDurationSeconds.isFinite && audioDurationSeconds >= 0
            && ((timedCharacters == 0) == (audioDurationSeconds == 0))
    }
}

private struct DailyTimedStatistics: Codable, Equatable, Sendable {
    let timedCharacters: Int
    let audioDurationSeconds: Double
}

private struct DailyCharacterStatisticsFile: Codable, Equatable, Sendable {
    var version: Int
    var dailyTotals: [String: Int]
    var dailyTimedStatistics: [String: DailyTimedStatistics]

    private enum CodingKeys: String, CodingKey { case version, dailyTotals, dailyTimedStatistics }

    init(version: Int = 2, dailyTotals: [String: Int] = [:],
         dailyTimedStatistics: [String: DailyTimedStatistics] = [:]) {
        self.version = version
        self.dailyTotals = dailyTotals
        self.dailyTimedStatistics = dailyTimedStatistics
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        version = try container.decode(Int.self, forKey: .version)
        guard version == 1 || version == 2 else { throw DailyCharacterStatisticsStoreError.unsupportedVersion }
        dailyTotals = try container.decode([String: Int].self, forKey: .dailyTotals)
        dailyTimedStatistics = version == 1 ? [:]
            : try container.decode([String: DailyTimedStatistics].self, forKey: .dailyTimedStatistics)
    }

    func snapshot(for day: String) -> DailyStatisticsSnapshot {
        let timed = dailyTimedStatistics[day]
        return DailyStatisticsSnapshot(totalCharacters: dailyTotals[day] ?? 0,
                                       timedCharacters: timed?.timedCharacters ?? 0,
                                       audioDurationSeconds: timed?.audioDurationSeconds ?? 0)
    }
}

public enum DailyCharacterStatisticsStoreError: LocalizedError, Equatable {
    case unsupportedVersion
    case invalidCharacterCount
    case invalidStoredData
    case overflow

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion: "每日字符统计文件版本不受支持"
        case .invalidCharacterCount: "每日字符增加量必须大于零"
        case .invalidStoredData: "每日字符统计文件内容无效"
        case .overflow: "每日字符统计数量超出支持范围"
        }
    }
}

public final class LocalDailyCharacterStatisticsStore: @unchecked Sendable {
    public let fileURL: URL

    public init(fileURL: URL = LocalDailyCharacterStatisticsStore.productionFileURL) {
        self.fileURL = fileURL.standardizedFileURL
    }

    public static var productionFileURL: URL {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return root
            .appendingPathComponent("VoiceInput", isDirectory: true)
            .appendingPathComponent("daily-character-statistics.json", isDirectory: false)
    }

    public static func forCurrentProcess(
        arguments: [String] = ProcessInfo.processInfo.arguments
    ) -> LocalDailyCharacterStatisticsStore {
        guard
            let flagIndex = arguments.firstIndex(of: "--qa-statistics-file"),
            arguments.indices.contains(flagIndex + 1)
        else { return LocalDailyCharacterStatisticsStore() }

        let requestedURL = URL(fileURLWithPath: arguments[flagIndex + 1]).standardizedFileURL
        let temporaryURL = FileManager.default.temporaryDirectory.standardizedFileURL
        guard requestedURL.path.hasPrefix(temporaryURL.path + "/") else {
            return LocalDailyCharacterStatisticsStore()
        }
        return LocalDailyCharacterStatisticsStore(fileURL: requestedURL)
    }

    public func total(
        for date: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> Int {
        try snapshot(for: date, calendar: calendar).totalCharacters
    }

    public func snapshot(
        for date: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> DailyStatisticsSnapshot {
        try load().snapshot(for: DailyCharacterDay.key(for: date, calendar: calendar))
    }

    @discardableResult
    public func record(
        characterCount: Int,
        at date: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> Int {
        try record(characterCount: characterCount, audioDurationSeconds: nil,
                   at: date, calendar: calendar).totalCharacters
    }

    @discardableResult
    public func record(
        characterCount: Int,
        audioDurationSeconds: Double?,
        at date: Date = Date(),
        calendar: Calendar = .autoupdatingCurrent
    ) throws -> DailyStatisticsSnapshot {
        guard characterCount > 0 else { throw DailyCharacterStatisticsStoreError.invalidCharacterCount }
        var statistics = try load()
        let dayKey = DailyCharacterDay.key(for: date, calendar: calendar)
        let updated = try statistics.snapshot(for: dayKey)
            .adding(characterCount: characterCount, audioDurationSeconds: audioDurationSeconds)
        statistics.version = 2
        statistics.dailyTotals[dayKey] = updated.totalCharacters
        if updated.timedCharacters > 0 {
            statistics.dailyTimedStatistics[dayKey] = DailyTimedStatistics(
                timedCharacters: updated.timedCharacters, audioDurationSeconds: updated.audioDurationSeconds
            )
        }
        try save(statistics)
        return updated
    }

    private func load() throws -> DailyCharacterStatisticsFile {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return DailyCharacterStatisticsFile()
        }
        let data = try Data(contentsOf: fileURL)
        let statistics = try JSONDecoder().decode(DailyCharacterStatisticsFile.self, from: data)
        guard statistics.dailyTotals.allSatisfy({ day, total in
            DailyCharacterDay.isValid(day) && total >= 0
        }), statistics.dailyTimedStatistics.allSatisfy({ day, _ in
            DailyCharacterDay.isValid(day) && statistics.dailyTotals[day] != nil
                && statistics.snapshot(for: day).isValid
        }) else {
            throw DailyCharacterStatisticsStoreError.invalidStoredData
        }
        return statistics
    }

    private func save(_ statistics: DailyCharacterStatisticsFile) throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o700],
            ofItemAtPath: directoryURL.path
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(statistics).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600],
            ofItemAtPath: fileURL.path
        )
    }
}
