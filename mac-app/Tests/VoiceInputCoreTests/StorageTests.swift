import Foundation
import VoiceInputCore

private func withTemporaryDirectory(_ test: (URL) throws -> Void) throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputStorageTests-\(UUID())")
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try test(root)
}

private func concurrentHistoryAppendsKeepEveryEntry(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        let store = LocalInputHistoryStore(fileURL: root.appendingPathComponent("history.json"))
        let errors = StorageTestErrors()
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            do {
                try store.append(InputHistoryEntry(rewrittenText: "fixture", rawText: "fixture", removedTokens: []))
            } catch { errors.record(error) }
        }
        tests.check(errors.isEmpty, "UB-STORE 历史并发写入无异常")
        let entries = try store.load()
        tests.check(entries.count == 100, "UB-STORE-01 并发历史保留100条记录")
        tests.check(Set(entries.map(\.id)).count == 100, "UB-STORE-01 历史ID不丢失")
    }
}

private func concurrentStatisticsKeepEveryCompletion(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        let store = LocalDailyCharacterStatisticsStore(fileURL: root.appendingPathComponent("statistics.json"))
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let errors = StorageTestErrors()
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            do { _ = try store.record(characterCount: 2, audioDurationSeconds: 1, at: date) }
            catch { errors.record(error) }
        }
        tests.check(errors.isEmpty, "UB-STORE 统计并发写入无异常")
        let snapshot = try store.snapshot(for: date)
        tests.check(snapshot == DailyStatisticsSnapshot(totalCharacters: 200, timedCharacters: 200, audioDurationSeconds: 100), "UB-STORE-02 并发统计保留全部字符和时长")
    }
}

private func concurrentConfigurationStagesKeepBothUpdates(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        for index in 0..<20 {
            let store = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("config-\(index).json"))
            let baseline = LocalModelConfiguration.default
            try store.save(baseline)
            let errors = StorageTestErrors()
            DispatchQueue.concurrentPerform(iterations: 2) { stage in
                do {
                    if stage == 0 {
                        var asr = baseline.asr
                        asr.apiKey = "synthetic-asr"
                        try store.save(asr: asr)
                    } else {
                        var rewrite = baseline.rewrite
                        rewrite.apiKey = "synthetic-rewrite"
                        try store.save(rewrite: rewrite)
                    }
                } catch { errors.record(error) }
            }
            tests.check(errors.isEmpty, "UB-STORE 分阶段保存无异常")
            let saved = try store.load()
            tests.check(saved.asr.apiKey == "synthetic-asr", "UB-STORE-03 ASR更新不被LLM保存覆盖")
            tests.check(saved.rewrite.apiKey == "synthetic-rewrite", "UB-STORE-03 LLM更新不被ASR保存覆盖")
        }
    }
}

private func usageSaveRestoresPrivateDirectoryPermissions(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)
        let store = LocalDailyModelUsageStore(fileURL: root.appendingPathComponent("usage.json"))
        try store.record(stage: .asr, modelID: "fixture", audioSeconds: 1)
        let directory = try FileManager.default.attributesOfItem(atPath: root.path)
        let file = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        tests.check((directory[.posixPermissions] as? NSNumber)?.intValue == 0o700, "UB-STORE-04 既有目录权限统一为0700")
        tests.check((file[.posixPermissions] as? NSNumber)?.intValue == 0o600, "UB-STORE-04 文件权限0600")
    }
}

private func historyRetriesReplaceTheSameEntryWithoutDuplicates(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        let store = LocalInputHistoryStore(fileURL: root.appendingPathComponent("history.json"), maximumEntries: 2)
        var entry = InputHistoryEntry(rewrittenText: "first", rawText: "fixture", removedTokens: [])
        try store.append(entry)
        entry.rewrittenText = "updated"
        try store.append(entry)
        let entries = try store.load()
        tests.check(entries == [entry], "UB-STORE-05 重试同ID不重复写入")
        try store.remove(id: entry.id)
        try store.remove(id: entry.id)
        let remaining = try store.load()
        tests.check(remaining.isEmpty, "UB-STORE-05 重复删除幂等")
    }
}

private final class StorageTestErrors: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func record(_ error: Error) { lock.withLock { count += 1 } }
    var isEmpty: Bool { lock.withLock { count == 0 } }
}

private func failedReplacementLeavesNoTemporaryFile(_ tests: inout TestHarness) throws {
    try withTemporaryDirectory { root in
        let destination = root.appendingPathComponent("occupied")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let sentinel = destination.appendingPathComponent("keep.txt")
        try Data("fixture".utf8).write(to: sentinel)
        let store = LocalModelConfigurationStore(fileURL: destination)
        do {
            try store.save(.default)
            tests.check(false, "UB-STORE-06 不能把目录替换为文件")
        } catch {
            tests.check((try? Data(contentsOf: sentinel)) == Data("fixture".utf8), "UB-STORE-06 替换失败保留原目录内容")
            let children = try FileManager.default.contentsOfDirectory(atPath: root.path)
            tests.check(children == ["occupied"], "UB-STORE-06 替换失败清除本轮临时文件")
        }
    }
}

func testConcurrentStorage(_ tests: inout TestHarness) throws {
    try concurrentHistoryAppendsKeepEveryEntry(&tests)
    try concurrentStatisticsKeepEveryCompletion(&tests)
    try concurrentConfigurationStagesKeepBothUpdates(&tests)
    try usageSaveRestoresPrivateDirectoryPermissions(&tests)
    try historyRetriesReplaceTheSameEntryWithoutDuplicates(&tests)
    try failedReplacementLeavesNoTemporaryFile(&tests)
}
