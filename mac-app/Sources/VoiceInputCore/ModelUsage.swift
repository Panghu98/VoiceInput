import Foundation

public struct LLMTokenUsage: Codable, Equatable, Sendable {
    public let input: Int
    public let output: Int
    public let total: Int

    public init(input: Int, output: Int, total: Int) {
        self.input = input
        self.output = output
        self.total = total
    }

    public var isValid: Bool {
        let sum = input.addingReportingOverflow(output)
        return input >= 0 && output >= 0 && !sum.overflow && total == sum.partialValue
    }

    public static func parse(_ data: Data) -> Self? {
        struct Response: Decodable {
            struct Usage: Decodable {
                let prompt_tokens: Int
                let completion_tokens: Int
                let total_tokens: Int
            }
            let usage: Usage
        }
        guard let usage = try? JSONDecoder().decode(Response.self, from: data).usage else { return nil }
        let result = Self(input: usage.prompt_tokens, output: usage.completion_tokens, total: usage.total_tokens)
        return result.isValid ? result : nil
    }
}

/// Server responses contain cumulative duration, including repeated partial results.
public struct ASRUsageAccumulator: Sendable {
    public private(set) var seconds: Double?
    public init() {}

    public mutating func observe(milliseconds: Double?) {
        guard let milliseconds, milliseconds.isFinite, milliseconds >= 0 else { return }
        seconds = max(seconds ?? 0, milliseconds / 1_000)
    }
}

public enum ModelUsageStage: String, Codable, Sendable { case asr, llm }

public struct ModelUsageSummary: Codable, Equatable, Sendable, Identifiable {
    public var stage: ModelUsageStage
    public var modelID: String
    public var requests = 0
    public var unknownRequests = 0
    public var inputTokens = 0
    public var outputTokens = 0
    public var totalTokens = 0
    public var audioSeconds = 0.0
    public var id: String { stage.rawValue + ":" + modelID }
    public var knownRequests: Int { requests - unknownRequests }

    public init(stage: ModelUsageStage, modelID: String) {
        self.stage = stage
        self.modelID = modelID
    }

    var isValid: Bool {
        !modelID.isEmpty && requests >= 0 && unknownRequests >= 0 && unknownRequests <= requests
            && LLMTokenUsage(input: inputTokens, output: outputTokens, total: totalTokens).isValid
            && audioSeconds.isFinite && audioSeconds >= 0
            && (stage == .asr ? totalTokens == 0 : audioSeconds == 0)
            && (knownRequests > 0 || (totalTokens == 0 && audioSeconds == 0))
    }

    mutating func add(_ value: Self) throws {
        func sum(_ a: Int, _ b: Int) throws -> Int {
            let result = a.addingReportingOverflow(b)
            guard !result.overflow else { throw ModelUsageStoreError.invalidData }
            return result.partialValue
        }
        requests = try sum(requests, value.requests)
        unknownRequests = try sum(unknownRequests, value.unknownRequests)
        inputTokens = try sum(inputTokens, value.inputTokens)
        outputTokens = try sum(outputTokens, value.outputTokens)
        totalTokens = try sum(totalTokens, value.totalTokens)
        audioSeconds += value.audioSeconds
        guard isValid else { throw ModelUsageStoreError.invalidData }
    }
}

public struct DailyModelUsageSnapshot: Codable, Equatable, Sendable {
    public var models: [ModelUsageSummary]
    public init(models: [ModelUsageSummary] = []) { self.models = models }
    public var asr: ModelUsageSummary { aggregate(.asr) }
    public var llm: ModelUsageSummary { aggregate(.llm) }

    private func aggregate(_ stage: ModelUsageStage) -> ModelUsageSummary {
        // Store validation checks aggregate overflow before exposing a snapshot.
        var total = ModelUsageSummary(stage: stage, modelID: "total")
        for model in models where model.stage == stage { try? total.add(model) }
        return total
    }

    func validate() throws {
        guard models.allSatisfy(\.isValid), Set(models.map(\.id)).count == models.count else {
            throw ModelUsageStoreError.invalidData
        }
        for stage in [ModelUsageStage.asr, .llm] {
            var total = ModelUsageSummary(stage: stage, modelID: "total")
            for model in models where model.stage == stage { try total.add(model) }
        }
    }
}

public enum ModelUsageStoreError: Error { case invalidData }

public struct ModelUsageDay: Equatable, Identifiable, Sendable {
    public let id: String
    public let date: Date
    public let usage: DailyModelUsageSnapshot

    public init(date: Date, usage: DailyModelUsageSnapshot,
                calendar: Calendar = .autoupdatingCurrent) {
        self.id = DailyCharacterDay.key(for: date, calendar: calendar)
        self.date = date
        self.usage = usage
    }

    public static func recentDates(through date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        let end = calendar.startOfDay(for: date)
        guard let threeMonthsAgo = calendar.date(byAdding: .month, value: -3, to: end),
              let first = calendar.date(byAdding: .day, value: 1, to: threeMonthsAgo) else { return [] }
        var dates: [Date] = []
        var next = first
        while next <= end {
            dates.append(next)
            guard let following = calendar.date(byAdding: .day, value: 1, to: next), following > next else { break }
            next = following
        }
        return dates
    }
}

/// A lock keeps read-modify-write atomic across independent ASR and LLM callbacks.
public final class LocalDailyModelUsageStore: @unchecked Sendable {
    public let fileURL: URL
    private let lock = NSLock()
    private struct File: Codable {
        var version = 1
        var days: [String: DailyModelUsageSnapshot] = [:]
    }

    public init(fileURL: URL = productionFileURL) { self.fileURL = fileURL.standardizedFileURL }
    public static var productionFileURL: URL {
        LocalDailyCharacterStatisticsStore.productionFileURL.deletingLastPathComponent()
            .appendingPathComponent("daily-model-usage.json")
    }

    public static func forCurrentProcess(arguments: [String] = ProcessInfo.processInfo.arguments) -> LocalDailyModelUsageStore {
        // Reuse the existing QA statistics override so a fixture cannot write production usage.
        let statistics = LocalDailyCharacterStatisticsStore.forCurrentProcess(arguments: arguments)
        guard statistics.fileURL != LocalDailyCharacterStatisticsStore.productionFileURL else { return .init() }
        return .init(fileURL: statistics.fileURL.deletingPathExtension().appendingPathExtension("model-usage.json"))
    }

    public func snapshot(for date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) throws -> DailyModelUsageSnapshot {
        lock.lock()
        defer { lock.unlock() }
        return try load().days[DailyCharacterDay.key(for: date, calendar: calendar)] ?? .init()
    }

    public func history(through date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) throws -> [ModelUsageDay] {
        lock.lock()
        defer { lock.unlock() }
        let file = try load()
        return ModelUsageDay.recentDates(through: date, calendar: calendar).map { day in
            ModelUsageDay(date: day, usage: file.days[DailyCharacterDay.key(for: day, calendar: calendar)] ?? .init(), calendar: calendar)
        }
    }

    public func prune(through date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) throws {
        lock.lock()
        defer { lock.unlock() }
        var file = try load()
        let oldCount = file.days.count
        retainRecentDays(in: &file, through: date, calendar: calendar)
        if file.days.count != oldCount { try save(file) }
    }

    public func record(stage: ModelUsageStage, modelID: String, tokens: LLMTokenUsage? = nil,
                       audioSeconds: Double? = nil, at date: Date = Date(),
                       calendar: Calendar = .autoupdatingCurrent) throws {
        lock.lock()
        defer { lock.unlock() }
        var entry = ModelUsageSummary(stage: stage, modelID: modelID)
        entry.requests = 1
        switch stage {
        case .llm:
            guard audioSeconds == nil else { throw ModelUsageStoreError.invalidData }
            if let tokens {
                guard tokens.isValid else { throw ModelUsageStoreError.invalidData }
                entry.inputTokens = tokens.input
                entry.outputTokens = tokens.output
                entry.totalTokens = tokens.total
            } else { entry.unknownRequests = 1 }
        case .asr:
            guard tokens == nil else { throw ModelUsageStoreError.invalidData }
            if let audioSeconds {
                guard audioSeconds.isFinite, audioSeconds >= 0 else { throw ModelUsageStoreError.invalidData }
                entry.audioSeconds = audioSeconds
            } else { entry.unknownRequests = 1 }
        }
        guard entry.isValid else { throw ModelUsageStoreError.invalidData }
        var file = try load()
        let day = DailyCharacterDay.key(for: date, calendar: calendar)
        var snapshot = file.days[day] ?? .init()
        if let index = snapshot.models.firstIndex(where: { $0.id == entry.id }) {
            try snapshot.models[index].add(entry)
        } else { snapshot.models.append(entry) }
        try snapshot.validate()
        file.days[day] = snapshot
        retainRecentDays(in: &file, through: date, calendar: calendar)
        try save(file)
    }

    private func retainRecentDays(in file: inout File, through date: Date, calendar: Calendar) {
        guard let start = ModelUsageDay.recentDates(through: date, calendar: calendar).first else { return }
        let key = DailyCharacterDay.key(for: start, calendar: calendar)
        file.days = file.days.filter { $0.key >= key }
    }

    private func save(_ file: File) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(file).write(to: fileURL, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    private func load() throws -> File {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return File() }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: fileURL))
        guard file.version == 1 else { throw ModelUsageStoreError.invalidData }
        for (day, snapshot) in file.days {
            guard DailyCharacterDay.isValid(day) else { throw ModelUsageStoreError.invalidData }
            try snapshot.validate()
        }
        return file
    }
}
