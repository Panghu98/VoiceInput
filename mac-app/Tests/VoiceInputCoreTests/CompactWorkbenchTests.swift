import Foundation
import VoiceInputCore

func testCompactWorkbench(_ tests: inout TestHarness) throws {
    let legacyJSON = """
    {"id":"00000000-0000-0000-0000-000000000301","timestamp":0,"rewrittenText":"安排会议","rawText":"嗯 安排会议","removedTokens":[]}
    """
    let legacy = try JSONDecoder().decode(InputHistoryEntry.self, from: Data(legacyJSON.utf8))
    tests.check(legacy.writingMode == nil, "UT-301 旧记录没有模式时仍可读取且不猜测")
    let raw = SpeechResultFactory.make(rawText: "VoiceInput 原声", rewriteResult: nil, writingMode: .verbatim)
    let rewrite = SpeechResultFactory.make(rawText: "安排会议", rewriteResult: .init(
        rewrittenText: "安排会议", removedTokens: [], grammarValid: true, grammarIssues: []), writingMode: .rewrite)
    let fallback = SpeechResultFactory.make(rawText: "回退输入", rewriteResult: nil, writingMode: .rewrite)
    tests.check(raw.writingMode == .verbatim && rewrite.writingMode == .rewrite && fallback.writingMode == .rewrite,
                "UT-303 工厂按所选模式标记原声、改写与回退记录")
    let decoded = try JSONDecoder().decode(InputHistoryEntry.self, from: JSONEncoder().encode(rewrite))
    tests.check(decoded == rewrite, "UT-301 新模式字段编解码往返不丢失")
    let entries = [legacy, raw, rewrite, fallback]
    tests.check(InputHistoryFilter.all.entries(in: entries).count == 4, "UT-302 全部包含旧记录")
    tests.check(InputHistoryFilter.rewrite.entries(in: entries).map(\.id) == [rewrite.id, fallback.id],
                "UT-302 文字相同或回退仍按已记录的改写模式筛选")
    tests.check(InputHistoryFilter.verbatim.entries(in: entries, matching: " voiceinput ").map(\.id) == [raw.id],
                "UT-302 模式与忽略大小写及首尾空格的搜索组合")
    tests.check(InputHistoryFilter.all.entries(in: entries, matching: "嗯").map(\.id) == [legacy.id],
                "UT-302 原声内容可搜索")
    tests.check(InputHistoryFilter.rewrite.entries(in: entries, matching: "不存在").isEmpty,
                "UT-302 无匹配返回空列表")

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("compact-workbench-\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    let path = root.appendingPathComponent("history.json")
    try Data("{\"version\":1,\"entries\":[\(legacyJSON)]}".utf8).write(to: path)
    let store = LocalInputHistoryStore(fileURL: path)
    try store.append(raw)
    try store.append(rewrite)
    let reloaded = try LocalInputHistoryStore(fileURL: path).load()
    tests.check(reloaded.count == 3 && reloaded.contains(legacy) && reloaded.contains(raw) && reloaded.contains(rewrite),
                "UT-304 INT-01 真实历史文件追加并重载，保留旧记录与新模式")
    let permissions = try FileManager.default.attributesOfItem(atPath: path.path)[.posixPermissions] as? NSNumber
    tests.check(permissions?.intValue == 0o600, "UT-304 INT-01 写入后历史文件仍为0600")

    let suite = "com.panghu.voiceinput.qa.compact-\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let preferenceStore = ProductPreferencesStore(defaults: defaults)
    var preferences = preferenceStore.load()
    try preferences.addDictionaryWord("  DeepSeek  ")
    preferenceStore.save(preferences)
    tests.check(preferenceStore.load().dictionaryWords.contains("DeepSeek"), "UT-304 INT-01 快添词条清理空白后真实偏好重载")
    do {
        try preferences.addDictionaryWord("DeepSeek")
        tests.check(false, "UT-304 重复快添须拒绝")
    } catch {
        tests.check(error as? DictionaryWordError == .duplicate, "UT-304 重复快添须拒绝")
    }
}
