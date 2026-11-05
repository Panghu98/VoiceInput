import Foundation
import VoiceInputCore

func testUsageHistoryRetention(_ tests: inout TestHarness) throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h))!
    }
    let today = date(2026, 11, 4)
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputRetentionTests.\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let usage = LocalDailyModelUsageStore(fileURL: root.appendingPathComponent("usage.json"))
    try usage.record(stage: .asr, modelID: "asr-a", audioSeconds: 302, at: today, calendar: calendar)
    try usage.record(stage: .asr, modelID: "asr-b", audioSeconds: 100, at: today, calendar: calendar)
    try usage.record(stage: .llm, modelID: "llm-a", tokens: .init(input: 4000, output: 1600, total: 5600), at: today, calendar: calendar)
    try usage.record(stage: .llm, modelID: "llm-b", at: today, calendar: calendar)
    let days = try usage.history(through: today, calendar: calendar)
    tests.check(days.count == 92 && days.first?.id == "2026-08-05" && days.last?.id == "2026-11-04", "UT-RANGE-01 最近三个月每天一项，包含今天")
    tests.check(days.dropLast().allSatisfy { $0.usage.models.isEmpty }, "UT-RANGE-02 空日期保持零用量")
    tests.check(days.last?.usage.asr.audioSeconds == 402 && days.last?.usage.llm.totalTokens == 5600 && days.last?.usage.llm.unknownRequests == 1, "UT-RANGE-03 分模型与未知用量保留")
    let leap = ModelUsageDay.recentDates(through: date(2024, 5, 31), calendar: calendar)
    tests.check(leap.first.map { DailyCharacterDay.key(for: $0, calendar: calendar) } == "2024-03-01" && leap.count == 92, "UT-RANGE-04 月底及闰年按日历计算")
    var newYork = Calendar(identifier: .gregorian)
    newYork.timeZone = TimeZone(identifier: "America/New_York")!
    let dstEnd = newYork.date(from: DateComponents(year: 2026, month: 5, day: 1))!
    let dstDays = ModelUsageDay.recentDates(through: dstEnd, calendar: newYork)
    tests.check(Set(dstDays.map { DailyCharacterDay.key(for: $0, calendar: newYork) }).count == dstDays.count, "UT-RANGE-05 夏令时不重复或跳过日期")
    try usage.record(stage: .asr, modelID: "old-asr", audioSeconds: 1, at: date(2026, 7, 1), calendar: calendar)
    try usage.prune(through: today, calendar: calendar)
    let old = try usage.snapshot(for: date(2026, 7, 1), calendar: calendar)
    tests.check(old.models.isEmpty, "UT-RANGE-06 清理三个月以前的统计")
    let history = LocalInputHistoryStore(fileURL: root.appendingPathComponent("history.json"))
    for d in [4, 3] { try history.append(.init(timestamp: date(2026, 11, d), rewrittenText: "固定测试", rawText: "测试", removedTokens: [])) }
    try history.append(.init(timestamp: date(2026, 10, 29, 0), rewrittenText: "七天边界", rawText: "边界", removedTokens: []))
    try history.append(.init(timestamp: date(2026, 10, 28), rewrittenText: "过期记录", rawText: "过期", removedTokens: []))
    let seven = try history.prune(retention: .sevenDays, now: today, calendar: calendar)
    tests.check(seven.count == 3 && seven.last?.timestamp == date(2026, 10, 29, 0), "UT-RETENTION-01 七个自然日含边界")
    let one = try history.prune(retention: .oneDay, now: today, calendar: calendar)
    tests.check(one.count == 1 && one.first?.timestamp == today, "UT-RETENTION-02 一天仅保留今天")
    let thirty = try history.prune(retention: .thirtyDays, now: today, calendar: calendar)
    let reloaded = try history.load()
    tests.check(thirty.count == 1 && reloaded == thirty, "UT-RETENTION-03 延长不恢复已删除记录，磁盘重载一致")
    let after = try usage.history(through: today, calendar: calendar)
    tests.check(after.last?.usage == days.last?.usage && after.count == 92, "UT-RETENTION-04 历史清理不影响用量")
    let suite = "VoiceInputQA.retention.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let prefs = ProductPreferencesStore(defaults: defaults)
    tests.check(prefs.load().historyRetention == .sevenDays && prefs.load().historyEnabled, "UT-RETENTION-05 新用户默认保存七天")
    defaults.set(false, forKey: ProductPreferencesStore.historyEnabledKey)
    tests.check(!prefs.load().historyEnabled, "UT-RETENTION-06 保留旧用户显式关闭")
    var value = prefs.load(); value.historyRetention = .thirtyDays; prefs.save(value)
    tests.check(prefs.load().historyRetention == .thirtyDays, "UT-RETENTION-07 期限持久化")
    tests.check(WritingMode.allCases.map(\.rawValue).sorted() == ["rewrite", "verbatim"], "UT-MODE-01 不提供翻译模式")
}
