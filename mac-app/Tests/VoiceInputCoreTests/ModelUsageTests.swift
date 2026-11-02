import Foundation
import VoiceInputCore

func testModelUsage(_ tests: inout TestHarness) throws {
    let usage = LLMTokenUsage.parse(Data(#"{"usage":{"prompt_tokens":21,"completion_tokens":9,"total_tokens":30,"completion_tokens_details":{"reasoning_tokens":4}}}"#.utf8))
    tests.check(usage == LLMTokenUsage(input: 21, output: 9, total: 30), "UT-USAGE-01 使用响应用量且不重复加推理 token")
    for json in [#"{}"#, #"{"usage":{"prompt_tokens":true,"completion_tokens":2,"total_tokens":3}}"#,
                 #"{"usage":{"prompt_tokens":-1,"completion_tokens":2,"total_tokens":1}}"#,
                 #"{"usage":{"prompt_tokens":1.5,"completion_tokens":2,"total_tokens":3}}"#,
                 #"{"usage":{"prompt_tokens":1,"completion_tokens":2,"total_tokens":4}}"#,
                 #"{"usage":{"prompt_tokens":9223372036854775807,"completion_tokens":1,"total_tokens":0}}"#] {
        tests.check(LLMTokenUsage.parse(Data(json.utf8)) == nil, "UT-USAGE-02 缺失或非法用量不能变成零或有效总量")
    }
    var duration = ASRUsageAccumulator()
    [1_000.0, 1_000, 800, 2_500].forEach { duration.observe(milliseconds: $0) }
    tests.check(duration.seconds == 2.5, "UT-USAGE-03 累计 ASR 时长取最大值而非相加")
    duration.observe(milliseconds: -.infinity)
    tests.check(duration.seconds == 2.5 && ASRUsageAccumulator().seconds == nil, "UT-USAGE-04 无效时长忽略且缺失保持未知")
    for compressed in [false, true] {
        let json = Data(#"{"audio_info":{"duration":2500},"result":{"text":"合成结果"}}"#.utf8)
        let payload = compressed ? try DoubaoGzip.compress(json) : json
        var frame = Data([0x11, 0x93, compressed ? 0x11 : 0x10, 0, 0xff, 0xff, 0xff, 0xff])
        let size = UInt32(payload.count)
        frame.append(contentsOf: [UInt8((size >> 24) & 255), UInt8((size >> 16) & 255), UInt8((size >> 8) & 255), UInt8(size & 255)])
        frame.append(payload)
        let response = try DoubaoASRFrameParser.parseResponse(frame)
        tests.check(response.event == .completed("合成结果") && response.audioDurationMilliseconds == 2500,
                    "UT-USAGE-05 实际二进制响应保留时长及文本，压缩=\(compressed)")
    }

    var readiness = SetupReadiness(hasSavedASR: true, microphoneAuthorized: true, deviceAvailable: true,
                                   accessibilityAuthorized: true, manualPasteSelected: false)
    tests.check(readiness.configurationIssues(hasCompleteModels: true).isEmpty, "UT-READY-11 全条件齐备才显示绿点")
    tests.check(readiness.configurationIssues(hasCompleteModels: false) == [.modelMissing]
                && readiness.canCompleteAutomatically, "UT-READY-12 LLM 缺失标红但不更改原有原声准入")
    readiness.accessibilityAuthorized = false
    readiness.manualPasteSelected = true
    tests.check(readiness.configurationIssues(hasCompleteModels: true) == [.accessibilityMissing]
                && readiness.canCompleteManually, "UT-READY-13 手动模式不伪装为自动输入就绪")

    let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputUsageTests.\(UUID())")
    defer { try? FileManager.default.removeItem(at: root) }
    let file = root.appendingPathComponent("usage.json")
    let store = LocalDailyModelUsageStore(fileURL: file)
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3_600)!
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let initial = try store.snapshot(for: date, calendar: calendar)
    tests.check(initial.models.isEmpty, "UT-STORE-01 新文件没有调用")
    try store.record(stage: .llm, modelID: "model-a", tokens: usage, at: date, calendar: calendar)
    try store.record(stage: .llm, modelID: "model-a", tokens: nil, at: date, calendar: calendar)
    try store.record(stage: .llm, modelID: "model-b", tokens: LLMTokenUsage(input: 4, output: 6, total: 10), at: date, calendar: calendar)
    try store.record(stage: .asr, modelID: "asr-a", audioSeconds: 2.5, at: date, calendar: calendar)
    try store.record(stage: .asr, modelID: "asr-a", at: date, calendar: calendar)
    let snapshot = try LocalDailyModelUsageStore(fileURL: file).snapshot(for: date, calendar: calendar)
    tests.check(snapshot.llm.totalTokens == 40 && snapshot.llm.inputTokens == 25
                && snapshot.llm.outputTokens == 15 && snapshot.llm.unknownRequests == 1,
                "UT-STORE-02 重载后分模型汇总且保留未知请求")
    tests.check(snapshot.asr.audioSeconds == 2.5 && snapshot.asr.unknownRequests == 1 && snapshot.models.count == 3,
                "UT-STORE-03 ASR 按时长单独累计")
    let tomorrow = date.addingTimeInterval(86_400)
    let empty = try store.snapshot(for: tomorrow, calendar: calendar)
    tests.check(empty.models.isEmpty, "UT-STORE-04 跨日清零但保留旧日数据")
    let oldDay = try store.snapshot(for: date, calendar: calendar)
    tests.check(oldDay == snapshot, "UT-STORE-08 跨日读取不删除上一日数据")
    var utc = calendar
    utc.timeZone = TimeZone(secondsFromGMT: 0)!
    let midnight = calendar.startOfDay(for: date)
    let shifted = try store.snapshot(for: midnight, calendar: utc)
    tests.check(shifted.models.isEmpty, "UT-STORE-09 日期键使用指定本机时区")
    let original = try Data(contentsOf: file)
    do {
        try store.record(stage: .llm, modelID: "overflow", tokens: LLMTokenUsage(input: Int.max, output: 0, total: Int.max), at: date, calendar: calendar)
        tests.check(false, "UT-STORE-10 汇总溢出拒绝保存")
    } catch {
        tests.check((try? Data(contentsOf: file)) == original, "UT-STORE-10 汇总溢出不破坏旧数据")
    }
    let concurrent = LocalDailyModelUsageStore(fileURL: root.appendingPathComponent("concurrent.json"))
    DispatchQueue.concurrentPerform(iterations: 50) { _ in
        try? concurrent.record(stage: .llm, modelID: "parallel", tokens: LLMTokenUsage(input: 1, output: 1, total: 2))
    }
    let combined = try concurrent.snapshot()
    tests.check(combined.llm.totalTokens == 100 && combined.llm.requests == 50, "UT-STORE-11 同时回调不会丢失累积")
    let permissions = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? NSNumber
    tests.check(permissions?.intValue == 0o600, "UT-STORE-05 统计文件权限 0600")
    let corrupted = Data("{corrupt}".utf8)
    try corrupted.write(to: file)
    do {
        try store.record(stage: .llm, modelID: "model-a", tokens: usage)
        tests.check(false, "UT-STORE-06 损坏文件拒绝覆盖")
    } catch {
        tests.check((try? Data(contentsOf: file)) == corrupted, "UT-STORE-06 损坏文件保持原样")
    }
    let unwritable = LocalDailyModelUsageStore(fileURL: file.appendingPathComponent("child.json"))
    do {
        try unwritable.record(stage: .asr, modelID: "asr", audioSeconds: 1)
        tests.check(false, "UT-STORE-07 写入失败向调用方报告")
    } catch { tests.check(true, "UT-STORE-07 写入失败向调用方报告") }
}
