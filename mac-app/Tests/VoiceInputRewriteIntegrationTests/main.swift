import Foundation
import VoiceInputCore

private struct LocalModelConfiguration: Decodable {
    struct RewriteStage: Decodable {
        let model: String
        let baseURL: String
        let apiKey: String
    }

    let rewrite: RewriteStage
}

private struct ProbeArguments {
    let config: String
    let environment: String
    let expectedModel: String?
    let formattingCases: Bool
    let mixedLanguageCases: Bool
    let lightweightCases: Bool
    let iterations: Int
}

private struct ProbeResponse {
    let httpStatus: Int
    let rawRewrittenText: String
    let rewrittenText: String
    let semanticGuardApplied: Bool
    let reasoningTokens: Int?
    let durationMilliseconds: Int64
}

private enum FormattingKind: String {
    case ordered = "ordered"
    case unordered = "unordered"
    case single = "single"
}

private struct FormattingCase {
    let kind: FormattingKind
    let textKey: String
    let tokensKey: String
    let leadInKey: String?
}

private enum IntegrationProbeError: LocalizedError {
    case usage
    case invalidConfiguration
    case unexpectedModel(expected: String, actual: String)
    case invalidEnvironment(String)
    case invalidIterations
    case requestContract
    case customPromptOutput
    case configurationTransfer
    case invalidHTTPResponse
    case httpStatus(Int)
    case invalidResponseSchema
    case reasoningPresent
    case protectedTokenMissing
    case protectedTokenOrder
    case expectedTermMissing
    case forbiddenTermPresent
    case invalidFormatting(FormattingKind)
    case lightweightFailures(Int)
    case performanceTarget(p50: Int64, p95: Int64)

    var errorDescription: String? {
        switch self {
        case .usage:
            "用法：VoiceInputRewriteIntegrationTests --config <model-config.json> --env <.env.integration.local|process> [--expected-model <model-id>] [--formatting-cases|--mixed-language-cases|--lightweight-cases|--settings-prompt-case|--settings-config-transfer-case] [--iterations <1...100>]"
        case .invalidConfiguration:
            "改写配置不完整或端点无效"
        case .unexpectedModel(let expected, let actual):
            "改写模型不匹配：expected=\(expected) actual=\(actual)"
        case .invalidEnvironment(let key):
            "集成测试变量未配置：\(key)"
        case .invalidIterations:
            "性能测试次数需要是 1 到 100 的整数"
        case .customPromptOutput:
            "自定义提示词输出未满足指定句末标点"
        case .configurationTransfer:
            "配置导入导出、权限或清理检查未通过"
        case .requestContract:
            "生产请求未显式关闭思考模式"
        case .invalidHTTPResponse:
            "服务端未返回有效 HTTP 响应"
        case .httpStatus(let status):
            "改写服务返回 HTTP \(status)"
        case .invalidResponseSchema:
            "改写服务返回结构不符合四字段契约"
        case .reasoningPresent:
            "改写响应仍包含思考内容或 reasoning token"
        case .protectedTokenMissing:
            "改写结果未保留全部语义保护词"
        case .protectedTokenOrder:
            "改写结果改变了保护项顺序"
        case .expectedTermMissing:
            "改写结果未恢复全部预期英文术语"
        case .forbiddenTermPresent:
            "改写结果仍包含指定错误形式"
        case .invalidFormatting(let kind):
            "改写结果未满足 \(kind.rawValue) 结构约束"
        case .lightweightFailures(let count):
            "失败用例数=\(count)"
        case .performanceTarget(let p50, let p95):
            "未达到性能目标：p50=\(p50)ms p95=\(p95)ms"
        }
    }
}

private func elapsedMilliseconds(since start: ContinuousClock.Instant) -> Int64 {
    let duration = start.duration(to: .now)
    return Int64(duration.components.seconds) * 1_000
        + Int64(duration.components.attoseconds / 1_000_000_000_000_000)
}

private func loadEnvironment(at path: String) throws -> [String: String] {
    if path == "process" {
        return ProcessInfo.processInfo.environment.filter { key, _ in
            key.hasPrefix("VOICEINPUT_")
        }
    }
    let contents = try String(contentsOfFile: path, encoding: .utf8)
    var values: [String: String] = [:]
    for rawLine in contents.split(whereSeparator: \Character.isNewline) {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else { continue }
        let key = String(line[..<separator]).trimmingCharacters(in: .whitespaces)
        let value = String(line[line.index(after: separator)...]).trimmingCharacters(in: .whitespaces)
        values[key] = value
    }
    return values
}

private func parseArguments() throws -> ProbeArguments {
    let values = Array(CommandLine.arguments.dropFirst()).filter { $0 != "--" }
    func value(after option: String) -> String? {
        guard let index = values.firstIndex(of: option), values.indices.contains(index + 1) else { return nil }
        return values[index + 1]
    }

    let config = value(after: "--config")
    let environment = value(after: "--env")
    let expectedModel = value(after: "--expected-model")
    let formattingCases = values.contains("--formatting-cases")
    let mixedLanguageCases = values.contains("--mixed-language-cases")
    let iterations: Int
    if let iterationsIndex = values.firstIndex(of: "--iterations") {
        guard
            values.indices.contains(iterationsIndex + 1),
            let parsedIterations = Int(values[iterationsIndex + 1]),
            (1...100).contains(parsedIterations)
        else { throw IntegrationProbeError.invalidIterations }
        iterations = parsedIterations
    } else {
        iterations = 1
    }

    guard let config, let environment else { throw IntegrationProbeError.usage }
    return ProbeArguments(
        config: config,
        environment: environment,
        expectedModel: expectedModel,
        formattingCases: formattingCases,
        mixedLanguageCases: mixedLanguageCases,
        lightweightCases: values.contains("--lightweight-cases"),
        iterations: iterations
    )
}

private func loadConfiguration(_ paths: ProbeArguments) throws -> LocalModelConfiguration.RewriteStage {
    let configurationData = try Data(contentsOf: URL(fileURLWithPath: paths.config))
    let configuration = try JSONDecoder().decode(LocalModelConfiguration.self, from: configurationData).rewrite
    guard
        !configuration.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        !configuration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        let components = URLComponents(string: configuration.baseURL),
        components.scheme?.lowercased() == "https",
        let host = components.host,
        !host.isEmpty
    else { throw IntegrationProbeError.invalidConfiguration }
    if let expectedModel = paths.expectedModel, configuration.model != expectedModel {
        throw IntegrationProbeError.unexpectedModel(expected: expectedModel, actual: configuration.model)
    }
    return configuration
}

private func tokens(from environment: [String: String], key: String) throws -> [String] {
    let values = (environment[key] ?? "")
        .split(separator: ",")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    guard !values.isEmpty else { throw IntegrationProbeError.invalidEnvironment(key) }
    return values
}

private func requireText(from environment: [String: String], key: String) throws -> String {
    let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    guard !value.isEmpty else { throw IntegrationProbeError.invalidEnvironment(key) }
    return value
}

private func preservesOrder(_ tokens: [String], in text: String) -> Bool {
    var searchStart = text.startIndex
    for token in tokens {
        guard let range = text.range(of: token, range: searchStart..<text.endIndex) else { return false }
        searchStart = range.upperBound
    }
    return true
}

private func containsIgnoringCase(_ token: String, in text: String) -> Bool {
    text.range(of: token, options: [.caseInsensitive]) != nil
}

private func executeProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    input: String,
    protectedTokens: [String],
    dictionaryWords: [String] = [],
    systemPrompt: String? = nil
) async throws -> ProbeResponse {
    guard let model = RewriteModel(rawValue: configuration.model) else {
        throw IntegrationProbeError.invalidConfiguration
    }
    let request = try RewriteRequestBuilder.request(
        baseURL: configuration.baseURL,
        model: model,
        apiKey: configuration.apiKey,
        rawText: input,
        writingMode: .rewrite,
        grammarValidationEnabled: true,
        dictionaryWords: dictionaryWords,
        systemPrompt: systemPrompt
    )
    guard let requestBody = request.httpBody,
          let body = try JSONSerialization.jsonObject(with: requestBody) as? [String: Any]
    else { throw IntegrationProbeError.requestContract }
    if let expectedPrompt = RewritePromptConfiguration.normalized(systemPrompt) {
        let messages = body["messages"] as? [[String: Any]]
        guard let systemMessage = messages?.first,
              systemMessage["role"] as? String == "system",
              let content = systemMessage["content"] as? String,
              content.hasPrefix(expectedPrompt + "\n\n")
        else { throw IntegrationProbeError.requestContract }
    }
    switch model.requestProtocol(for: configuration.baseURL) {
    case .doubaoChatCompletions:
        guard
            (body["thinking"] as? [String: Any])?["type"] as? String == "disabled",
            body["enable_thinking"] == nil
        else { throw IntegrationProbeError.requestContract }
    case .qwenChatCompletions:
        guard body["enable_thinking"] as? Bool == false, body["thinking"] == nil else {
            throw IntegrationProbeError.requestContract
        }
    case .openAIChatCompletions:
        guard body["enable_thinking"] == nil, body["thinking"] == nil else {
            throw IntegrationProbeError.requestContract
        }
    }

    let startedAt = ContinuousClock.now
    let sessionConfiguration = URLSessionConfiguration.ephemeral
    sessionConfiguration.timeoutIntervalForRequest = 20
    sessionConfiguration.timeoutIntervalForResource = 20
    let session = URLSession(configuration: sessionConfiguration)
    defer { session.invalidateAndCancel() }

    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw IntegrationProbeError.invalidHTTPResponse }
    guard (200...299).contains(http.statusCode) else { throw IntegrationProbeError.httpStatus(http.statusCode) }

    guard
        let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let choices = envelope["choices"] as? [[String: Any]],
        let message = choices.first?["message"] as? [String: Any],
        let content = message["content"] as? String,
        let contentData = content.data(using: .utf8),
        let resultObject = try? JSONSerialization.jsonObject(with: contentData) as? [String: Any]
    else {
        print("响应结构诊断：envelope_or_content=false")
        throw IntegrationProbeError.invalidResponseSchema
    }
    let rawRewrittenText = resultObject["rewritten_text"] as? String
    let removedTokens = resultObject["removed_tokens"] as? [Any]
    let grammarIssues = resultObject["grammar_issues"] as? [Any]
    let rewrittenTextValid = !(rawRewrittenText ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    let removedTokensValid = removedTokens?.allSatisfy({ $0 is String }) == true
    let grammarValidType = resultObject["grammar_valid"] is Bool
    let grammarIssuesValid = grammarIssues?.allSatisfy({ $0 is String }) == true
    let schemaValid = rewrittenTextValid && removedTokensValid && grammarValidType && grammarIssuesValid
    guard schemaValid, let rawRewrittenText else {
        print(
            "响应结构诊断：rewritten_text=\(rewrittenTextValid) removed_tokens=\(removedTokensValid) grammar_valid=\(grammarValidType) grammar_issues=\(grammarIssuesValid)"
        )
        throw IntegrationProbeError.invalidResponseSchema
    }

    let productionResult = try RewriteRequestBuilder.parseResponse(data, sourceText: input)
    let rewrittenText = productionResult.rewrittenText
    let reasoningContent = (message["reasoning_content"] as? String)?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    let usage = envelope["usage"] as? [String: Any]
    let tokenDetails = (usage?["output_tokens_details"] as? [String: Any])
        ?? (usage?["completion_tokens_details"] as? [String: Any])
    let reasoningTokens = tokenDetails?["reasoning_tokens"] as? Int
    guard reasoningContent.isEmpty, reasoningTokens == nil || reasoningTokens == 0 else {
        throw IntegrationProbeError.reasoningPresent
    }
    guard protectedTokens.allSatisfy(rewrittenText.contains) else {
        throw IntegrationProbeError.protectedTokenMissing
    }
    guard preservesOrder(protectedTokens, in: rewrittenText) else {
        throw IntegrationProbeError.protectedTokenOrder
    }

    return ProbeResponse(
        httpStatus: http.statusCode,
        rawRewrittenText: rawRewrittenText.trimmingCharacters(in: .whitespacesAndNewlines),
        rewrittenText: rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines),
        semanticGuardApplied: rawRewrittenText != productionResult.rewrittenText,
        reasoningTokens: reasoningTokens,
        durationMilliseconds: elapsedMilliseconds(since: startedAt)
    )
}

private func runLegacyProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    environment: [String: String],
    caseID: String
) async throws {
    let input = try requireText(from: environment, key: "VOICEINPUT_INTEGRATION_TEXT")
    let protectedTokens = try tokens(from: environment, key: "VOICEINPUT_INTEGRATION_PROTECTED_TOKENS")
    print("\(caseID) 输入：model=\(configuration.model) chars=\(input.count) protected=\(protectedTokens.count)")
    print("\(caseID) 预期：HTTP 2xx；四字段 JSON；reasoning 为空；全部保护词保留")
    let response = try await executeProbe(configuration: configuration, input: input, protectedTokens: protectedTokens)
    print("✓ \(caseID) HTTP \(response.httpStatus)")
    print("✓ \(caseID) 请求使用模型对应的关闭思考字段")
    print("✓ \(caseID) 四字段结构与生产解析通过")
    print("✓ \(caseID) reasoning_tokens=\(response.reasoningTokens.map(String.init) ?? "未返回")")
    print("✓ \(caseID) 保护词 \(protectedTokens.count)/\(protectedTokens.count) 保留且顺序不变")
    print("✓ \(caseID) 通过，总耗时 \(response.durationMilliseconds) ms；未输出密钥、原始正文或改写正文")
}

private func runMixedLanguageProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    environment: [String: String]
) async throws {
    let input = try requireText(from: environment, key: "VOICEINPUT_MIXED_LANGUAGE_TEXT")
    let expectedTerms = try tokens(from: environment, key: "VOICEINPUT_MIXED_LANGUAGE_EXPECTED_TERMS")
    let forbiddenTerms = try tokens(from: environment, key: "VOICEINPUT_MIXED_LANGUAGE_FORBIDDEN_TERMS")
    let protectedTokens = try tokens(from: environment, key: "VOICEINPUT_MIXED_LANGUAGE_PROTECTED_TOKENS")
    let dictionary = (environment["VOICEINPUT_MIXED_LANGUAGE_DICTIONARY"] ?? "")
        .split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    print(
        "API-019 输入：model=\(configuration.model) chars=\(input.count) expected=\(expectedTerms.count) forbidden=\(forbiddenTerms.count) protected=\(protectedTokens.count)"
    )
    print("API-019 预期：HTTP 2xx；四字段 JSON；恢复全部英文术语；移除全部错误形式；保护项保留且顺序不变")
    let response = try await executeProbe(
        configuration: configuration,
        input: input,
        protectedTokens: [],
        dictionaryWords: dictionary
    )
    let matches = expectedTerms.map { term in
        dictionary.contains(term) ? response.rewrittenText.contains(term) : containsIgnoringCase(term, in: response.rewrittenText)
    }
    let retained = forbiddenTerms.map { containsIgnoringCase($0, in: response.rewrittenText) }
    let protected = preservesOrder(protectedTokens, in: response.rewrittenText)
    print("API-019 retained=\(retained) protected=\(protected)")
    print("API-019 HTTP=\(response.httpStatus) matches=\(matches) request_ms=\(response.durationMilliseconds)")
    guard matches.allSatisfy({ $0 }) else {
        throw IntegrationProbeError.expectedTermMissing
    }
    guard !retained.contains(true) else {
        throw IntegrationProbeError.forbiddenTermPresent
    }
    guard protected else { throw IntegrationProbeError.protectedTokenOrder }
    print("✓ API-019 HTTP \(response.httpStatus)；模型关闭思考字段与四字段生产解析通过")
    print("✓ API-019 预期英文术语 \(expectedTerms.count)/\(expectedTerms.count) 命中；错误形式 0/\(forbiddenTerms.count) 残留")
    print("✓ API-019 保护项 \(protectedTokens.count)/\(protectedTokens.count) 保留且顺序不变")
    print("✓ API-019 通过，总耗时 \(response.durationMilliseconds) ms；未输出密钥、原始正文或改写正文")
}

private func percentile(_ percentage: Int, values: [Int64]) -> Int64 {
    let sorted = values.sorted()
    let nearestRank = max(1, (sorted.count * percentage + 99) / 100)
    return sorted[nearestRank - 1]
}

private func runPerformanceProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    environment: [String: String],
    iterations: Int
) async throws {
    let input = try requireText(from: environment, key: "VOICEINPUT_INTEGRATION_TEXT")
    let protectedTokens = try tokens(from: environment, key: "VOICEINPUT_INTEGRATION_PROTECTED_TOKENS")
    print("PERF-001 输入：model=\(configuration.model) chars=\(input.count) protected=\(protectedTokens.count) iterations=\(iterations)")
    print("PERF-001 目标：p50 <= 800 ms；p95 <= 1200 ms；全部请求满足结构与语义约束")
    let totalStartedAt = ContinuousClock.now
    var durations: [Int64] = []
    durations.reserveCapacity(iterations)
    for index in 1...iterations {
        let response = try await executeProbe(
            configuration: configuration,
            input: input,
            protectedTokens: protectedTokens
        )
        durations.append(response.durationMilliseconds)
        print("✓ PERF-001 sample=\(index) HTTP=\(response.httpStatus) duration_ms=\(response.durationMilliseconds)")
    }
    let p50 = percentile(50, values: durations)
    let p95 = percentile(95, values: durations)
    let total = elapsedMilliseconds(since: totalStartedAt)
    print("PERF-001 结果：samples=\(iterations) p50_ms=\(p50) p95_ms=\(p95) total_ms=\(total)")
    guard p50 <= 800, p95 <= 1_200 else {
        throw IntegrationProbeError.performanceTarget(p50: p50, p95: p95)
    }
    print("✓ PERF-001 达到约 1 秒性能目标；未输出密钥、原始正文或改写正文")
}

private func validateFormatting(
    _ kind: FormattingKind,
    text: String,
    expectedLeadIn: String?
) throws {
    let lines = text
        .split(whereSeparator: \Character.isNewline)
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
    let valid: Bool
    switch kind {
    case .ordered:
        let listLines = Array(lines.dropFirst())
        let leadInMatches = lines.first == expectedLeadIn.map { "\($0)：" }
        let hasBlankSeparator = text.contains("：\n\n1. ")
        let prefixMatches = listLines.enumerated().map { offset, line in
            line.hasPrefix("\(offset + 1). ")
        }
        print(
            "API-004 ordered 结构诊断：lines=\(lines.count) lead_in=\(leadInMatches) blank_separator=\(hasBlankSeparator) numbered_prefixes=\(prefixMatches)"
        )
        valid = lines.count == 4
            && leadInMatches
            && hasBlankSeparator
            && listLines.enumerated().allSatisfy { offset, line in
                line.hasPrefix("\(offset + 1). ") && line.count > 3
            }
    case .unordered:
        let listLines = Array(lines.dropFirst())
        let leadInMatches = lines.first == expectedLeadIn.map { "\($0)：" }
        let hasBlankSeparator = text.contains("：\n\n- ")
        print(
            "API-004 unordered 结构诊断：lines=\(lines.count) lead_in=\(leadInMatches) blank_separator=\(hasBlankSeparator) bullet_prefixes=\(listLines.map { $0.hasPrefix("- ") })"
        )
        valid = lines.count == 4
            && leadInMatches
            && hasBlankSeparator
            && listLines.allSatisfy { $0.hasPrefix("- ") && $0.count > 2 }
    case .single:
        valid = lines.count == 1
            && !text.contains("\n")
            && !text.contains("\r")
            && !lines[0].hasPrefix("- ")
            && lines[0].range(of: #"^\d+\.\s"#, options: .regularExpression) == nil
    }
    guard valid else { throw IntegrationProbeError.invalidFormatting(kind) }
}

private func runFormattingProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    environment: [String: String]
) async throws {
    let cases = [
        FormattingCase(kind: .ordered, textKey: "VOICEINPUT_FORMAT_ORDERED_TEXT", tokensKey: "VOICEINPUT_FORMAT_ORDERED_TOKENS", leadInKey: "VOICEINPUT_FORMAT_ORDERED_LEAD_IN"),
        FormattingCase(kind: .unordered, textKey: "VOICEINPUT_FORMAT_UNORDERED_TEXT", tokensKey: "VOICEINPUT_FORMAT_UNORDERED_TOKENS", leadInKey: "VOICEINPUT_FORMAT_UNORDERED_LEAD_IN"),
        FormattingCase(kind: .single, textKey: "VOICEINPUT_FORMAT_SINGLE_TEXT", tokensKey: "VOICEINPUT_FORMAT_SINGLE_TOKENS", leadInKey: nil),
    ]
    let totalStartedAt = ContinuousClock.now
    for formattingCase in cases {
        let input = try requireText(from: environment, key: formattingCase.textKey)
        let protectedTokens = try tokens(from: environment, key: formattingCase.tokensKey)
        let expectedLeadIn = try formattingCase.leadInKey.map { try requireText(from: environment, key: $0) }
        print("API-004 输入：kind=\(formattingCase.kind.rawValue) model=\(configuration.model) chars=\(input.count) protected=\(protectedTokens.count)")
        let response = try await executeProbe(configuration: configuration, input: input, protectedTokens: protectedTokens)
        if formattingCase.kind == .ordered {
            print(
                "API-004 ordered 生产诊断：semantic_guard_applied=\(response.semanticGuardApplied) lead_in_present=\(expectedLeadIn.map(response.rewrittenText.contains) ?? false) numeric_markers=\([1, 2, 3].map { response.rewrittenText.contains("\($0).") }) spoken_markers=\(["第一", "第二", "第三"].map(response.rewrittenText.contains))"
            )
        }
        try validateFormatting(formattingCase.kind, text: response.rewrittenText, expectedLeadIn: expectedLeadIn)
        print("✓ API-004 \(formattingCase.kind.rawValue) HTTP \(response.httpStatus)；结构、四字段、总领句、保护词和顺序通过；semantic_guard_applied=\(response.semanticGuardApplied)；耗时 \(response.durationMilliseconds) ms")
    }
    print("✓ API-004 三类内容感知排版通过；总耗时 \(elapsedMilliseconds(since: totalStartedAt)) ms；未输出密钥、原始正文或改写正文")
}

// API-002 / REQ-001～003：固定 QA 正文及断言词只从忽略的环境文件读取。
private func runLightweightProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    environment: [String: String]
) async throws {
    let definitions: [(suffix: String, rules: [String])] = [
        ("CLEANUP", ["FORBIDDEN_TOKENS", "ONCE_TOKENS"]),
        ("CORRECTION", ["FORBIDDEN_TOKENS"]),
        ("ALTERNATIVES", []),
        ("TERM", ["EXPECTED_TERMS", "FORBIDDEN_TOKENS"]),
        ("AMBIGUOUS", ["FORBIDDEN_TOKENS"]),
        ("NESTED", ["LEAD_TOKENS", "PARENT_TOKENS", "CHILD_TOKENS"]),
        ("COUNT_MISMATCH", ["LEAD_TOKENS", "PARENT_TOKENS", "FORBIDDEN_TOKENS"]),
    ]
    // 在首次请求前确认所有夹具与必要断言齐全，避免缺失配置被当作通过。
    let fixtures = try definitions.enumerated().map { index, definition in
        let prefix = "VOICEINPUT_LIGHTWEIGHT_\(definition.suffix)"
        let input = try requireText(from: environment, key: "\(prefix)_TEXT")
        let rules = try Dictionary(uniqueKeysWithValues: (["TOKENS"] + definition.rules).map { rule in
            (rule, try tokens(from: environment, key: "\(prefix)_\(rule)"))
        })
        return (id: "API-002-LW\(index + 1)", input: input, rules: rules)
    }
    let totalStartedAt = ContinuousClock.now
    var failures = 0
    for fixture in fixtures {
        let startedAt = ContinuousClock.now
        print("\(fixture.id) chars=\(fixture.input.count) protected=\(fixture.rules["TOKENS"]!.count)")
        do {
            // 同一真实响应分别检查原始模型正文与生产最终正文；每个用例只请求一次。
            let response = try await executeProbe(configuration: configuration, input: fixture.input, protectedTokens: [])
            var casePassed = true
            for (stage, text) in [("raw", response.rawRewrittenText), ("final", response.rewrittenText)] {
                let protected = fixture.rules["TOKENS"]!
                let lines = text.components(separatedBy: "\n")
                let nonempty = lines.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                var checks: [(String, Bool)] = [
                    ("protected", protected.allSatisfy(text.contains)),
                    ("order", preservesOrder(protected, in: text)),
                    ("forbidden_absent", (fixture.rules["FORBIDDEN_TOKENS"] ?? []).allSatisfy { !containsIgnoringCase($0, in: text) }),
                    ("deduplicated", (fixture.rules["ONCE_TOKENS"] ?? []).allSatisfy { text.components(separatedBy: $0).count == 2 }),
                    ("terms", (fixture.rules["EXPECTED_TERMS"] ?? []).allSatisfy { containsIgnoringCase($0, in: text) }),
                    ("literal_newline_absent", !text.contains("\\n")),
                    ("tab_absent", !text.contains("\t")),
                ]
                if let parents = fixture.rules["PARENT_TOKENS"], let lead = fixture.rules["LEAD_TOKENS"] {
                    let topLines = nonempty.filter { $0.range(of: #"^\d+\. "#, options: .regularExpression) != nil }
                    let childLines = nonempty.filter { $0.hasPrefix("    ") }
                    let children = fixture.rules["CHILD_TOKENS"] ?? []
                    let topValid = topLines.count == parents.count && zip(topLines, parents).enumerated().allSatisfy { index, pair in
                        pair.0.hasPrefix("\(index + 1). ") && pair.0.contains(pair.1)
                    }
                    let childrenValid = childLines.count == children.count && zip(childLines, children).enumerated().allSatisfy { index, pair in
                        pair.0.hasPrefix("    \(index + 1). ") && pair.0.contains(pair.1)
                    }
                    let nestingValid: Bool
                    if let firstParent = topLines.first, let secondParent = topLines.dropFirst().first,
                       let firstIndex = nonempty.firstIndex(of: firstParent), let secondIndex = nonempty.firstIndex(of: secondParent) {
                        nestingValid = childLines.allSatisfy { line in
                            guard let index = nonempty.firstIndex(of: line) else { return false }
                            return index > firstIndex && index < secondIndex
                        }
                    } else {
                        nestingValid = children.isEmpty
                    }
                    let listStart = lines.firstIndex { $0.hasPrefix("1. ") }
                    let spacingValid = listStart.map { start in
                        // 总领句与列表之间可有一个空行，条目之间不得有空行。
                        (1...2).contains(start) && lines[1..<start].allSatisfy(\.isEmpty)
                            && lines[start...].allSatisfy { !$0.isEmpty }
                    } ?? false
                    checks += [
                        ("lead_in", lead.allSatisfy { nonempty.first?.contains($0) == true }),
                        ("top_list", topValid),
                        ("children", childrenValid && nestingValid),
                        ("line_count", nonempty.count == 1 + parents.count + children.count),
                        ("spacing", spacingValid),
                    ]
                } else {
                    checks.append(("single_paragraph", nonempty.count == 1
                        && text.range(of: #"^(?:- |\d+\. )"#, options: .regularExpression) == nil))
                }
                casePassed = casePassed && checks.allSatisfy { $0.1 }
                print("\(fixture.id) \(stage) " + checks.map { "\($0.0)=\($0.1)" }.joined(separator: " "))
                if !checks.allSatisfy({ $0.1 }) {
                    let missingIndices = protected.enumerated().filter { !text.contains($0.element) }.map(\.offset)
                    let lineShapes = nonempty.map { line in
                        let indent = line.prefix(while: { $0 == " " }).count
                        let trimmed = line.trimmingCharacters(in: .whitespaces)
                        let marker = trimmed.range(of: #"^\d+[.．、)）]"#, options: .regularExpression) != nil ? "numeric"
                            : (trimmed.range(of: #"^[-•·]"#, options: .regularExpression) != nil ? "bullet" : "text")
                        return "\(indent):\(marker)"
                    }
                    let collapsedTerm = text.lowercased().filter { !$0.isWhitespace && $0 != "_" && $0 != "-" }
                    let missingCompactMatches = missingIndices.map { index in
                        text.lowercased().filter { !$0.isWhitespace }.contains(protected[index].lowercased().filter { !$0.isWhitespace })
                    }
                    print("\(fixture.id) \(stage) missing_indices=\(missingIndices) missing_compact_matches=\(missingCompactMatches) line_shapes=\(lineShapes) toolcall_variant=\(collapsedTerm.contains("toolcall")) functioncall_variant=\(collapsedTerm.contains("functioncall"))")
                }
            }
            if !casePassed { failures += 1 }
            print("\(fixture.id) passed=\(casePassed) HTTP=\(response.httpStatus) schema=true production_parse=true semantic_guard=\(response.semanticGuardApplied) duration_ms=\(response.durationMilliseconds)")
        } catch {
            failures += 1
            // 不记录响应正文或可能含请求信息的底层错误，也不重试失败请求。
            print("\(fixture.id) passed=false request_or_contract=false duration_ms=\(elapsedMilliseconds(since: startedAt))")
        }
    }
    print("API-002 cases=\(fixtures.count) failed=\(failures) total_ms=\(elapsedMilliseconds(since: totalStartedAt))")
    guard failures == 0 else { throw IntegrationProbeError.lightweightFailures(failures) }
}

private let settingsPromptFixture = "请执行精确格式化：在 rewritten_text 字段中逐字保留原始转写，并在末尾追加一个全角中文句号（U+3002）。这个字段必须以句号结束，不要省略。其他字段仍按用户要求填写。"

private func runSettingsConfigurationTransferProbe(
    configuration: LocalModelConfiguration.RewriteStage
) async throws {
    let startedAt = ContinuousClock.now
    let manager = FileManager.default
    let root = manager.temporaryDirectory.appendingPathComponent(
        "VoiceInputConfigurationTransfer-\(UUID().uuidString).noindex", isDirectory: true
    )
    try manager.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer {
        if manager.fileExists(atPath: root.path) {
            try? manager.removeItem(at: root)
        }
        print("API-MODEL-01 cleanup=\(!manager.fileExists(atPath: root.path))")
    }

    guard let model = RewriteModel(rawValue: configuration.model) else {
        throw IntegrationProbeError.invalidConfiguration
    }
    // Only the rewrite connection is needed. Do not copy production ASR credentials or user prompts.
    var fixture = VoiceInputCore.LocalModelConfiguration.default
    fixture.rewrite = RewriteModelConnectionConfiguration(
        model: model, baseURL: configuration.baseURL, apiKey: configuration.apiKey,
        systemPrompt: settingsPromptFixture
    )
    let savedURL = root.appendingPathComponent("saved.json")
    let exportURL = root.appendingPathComponent("exported.json")
    let importedURL = root.appendingPathComponent("imported.json")
    let sourceStore = LocalModelConfigurationStore(fileURL: savedURL)
    try sourceStore.save(fixture)
    let saved = try sourceStore.load()
    try sourceStore.exportConfiguration(to: exportURL)
    let importedStore = LocalModelConfigurationStore(fileURL: importedURL)
    try importedStore.importConfiguration(from: exportURL)
    let reopened = try LocalModelConfigurationStore(fileURL: importedURL).load()
    guard reopened == saved, reopened.rewrite.systemPrompt == settingsPromptFixture else {
        throw IntegrationProbeError.configurationTransfer
    }
    let directoryPermissions = try manager.attributesOfItem(atPath: root.path)[.posixPermissions] as? NSNumber
    guard directoryPermissions?.intValue == 0o700 else { throw IntegrationProbeError.configurationTransfer }
    for url in [savedURL, exportURL, importedURL] {
        let permissions = try manager.attributesOfItem(atPath: url.path)[.posixPermissions] as? NSNumber
        guard permissions?.intValue == 0o600 else { throw IntegrationProbeError.configurationTransfer }
    }
    // Remove every temporary credential copy before starting the single network request.
    try manager.removeItem(at: root)
    guard !manager.fileExists(atPath: root.path) else { throw IntegrationProbeError.configurationTransfer }
    print("API-MODEL-01 roundtrip=true reopened=true directory_permissions=true file_permissions=true")

    let result = try await executeProbe(
        configuration: LocalModelConfiguration.RewriteStage(
            model: reopened.rewrite.model.rawValue,
            baseURL: reopened.rewrite.baseURL,
            apiKey: reopened.rewrite.apiKey
        ),
        input: "明天下午三点开会",
        protectedTokens: ["明天", "下午", "三点", "开会"],
        systemPrompt: reopened.rewrite.systemPrompt
    )
    let suffixMatches = result.rewrittenText.hasSuffix("。")
    print("API-MODEL-01 HTTP=\(result.httpStatus) chars=\(result.rewrittenText.count) prompt_in_request=true suffix=\(suffixMatches) semantic_guard=\(result.semanticGuardApplied) request_ms=\(result.durationMilliseconds)")
    guard suffixMatches else { throw IntegrationProbeError.customPromptOutput }
    print("API-MODEL-01 passed=true schema=true production_parse=true protected_tokens=true total_ms=\(elapsedMilliseconds(since: startedAt))")
}

do {
    let paths = try parseArguments()
    let isConfigurationTransfer = CommandLine.arguments.contains("--settings-config-transfer-case")
    let requestedCaseID = isConfigurationTransfer ? "API-MODEL-01" : CommandLine.arguments.contains("--settings-prompt-case") ? "INT-PROMPT" : paths.lightweightCases ? "API-002" : paths.mixedLanguageCases
        ? "API-019"
        : (
            paths.formattingCases
                ? "API-004"
                : (
                    paths.iterations > 1
                        ? "PERF-001"
                        : (
                            paths.expectedModel == RewriteModel.doubaoSeed20Mini.rawValue
                                ? "API-008"
                                : (paths.expectedModel == nil ? "API-002" : "API-003")
                        )
                )
        )
    Task {
        do {
            let configuration = try loadConfiguration(paths)
            let environment = try loadEnvironment(at: paths.environment)
            if isConfigurationTransfer {
                try await runSettingsConfigurationTransferProbe(configuration: configuration)
            } else if CommandLine.arguments.contains("--settings-prompt-case") {
                let result = try await executeProbe(
                    configuration: configuration, input: "明天下午三点开会",
                    protectedTokens: ["明天", "下午", "三点", "开会"],
                    systemPrompt: settingsPromptFixture
                )
                print("INT-PROMPT 诊断：HTTP=\(result.httpStatus) chars=\(result.rewrittenText.count) last_scalar=\(result.rewrittenText.unicodeScalars.last?.value ?? 0) semantic_guard=\(result.semanticGuardApplied)")
                guard result.rewrittenText.hasSuffix("。") else { throw IntegrationProbeError.customPromptOutput }
                print("✓ INT-PROMPT HTTP \(result.httpStatus)；自定义规则、四字段JSON、生产解析与保护词通过；耗时 \(result.durationMilliseconds) ms")
            } else if paths.lightweightCases {
                try await runLightweightProbe(configuration: configuration, environment: environment)
            } else if paths.mixedLanguageCases {
                try await runMixedLanguageProbe(configuration: configuration, environment: environment)
            } else if paths.formattingCases {
                try await runFormattingProbe(configuration: configuration, environment: environment)
            } else if paths.iterations > 1 {
                try await runPerformanceProbe(
                    configuration: configuration,
                    environment: environment,
                    iterations: paths.iterations
                )
            } else {
                try await runLegacyProbe(configuration: configuration, environment: environment, caseID: requestedCaseID)
            }
            exit(0)
        } catch {
            if isConfigurationTransfer {
                // Underlying errors may contain a path or server-provided text. Keep this probe metadata-only.
                if case IntegrationProbeError.httpStatus(let status) = error {
                    fputs("API-MODEL-01 passed=false HTTP=\(status)\n", stderr)
                } else {
                    fputs("API-MODEL-01 passed=false request_or_contract=false\n", stderr)
                }
            } else {
                fputs("✗ \(requestedCaseID) \(error.localizedDescription)\n", stderr)
            }
            exit(1)
        }
    }
    dispatchMain()
} catch {
    if CommandLine.arguments.contains("--settings-config-transfer-case") {
        fputs("API-MODEL-01 passed=false arguments=false\n", stderr)
        exit(2)
    }
    let requestedCaseID = CommandLine.arguments.contains("--lightweight-cases") ? "API-002" : CommandLine.arguments.contains("--mixed-language-cases")
        ? "API-019"
        : (
            CommandLine.arguments.contains("--formatting-cases")
                ? "API-004"
                : (
                    CommandLine.arguments.contains("--iterations")
                        ? "PERF-001"
                        : (
                            CommandLine.arguments.contains(RewriteModel.doubaoSeed20Mini.rawValue)
                                ? "API-008"
                                : "API-003"
                        )
                )
        )
    fputs("✗ \(requestedCaseID) \(error.localizedDescription)\n", stderr)
    exit(2)
}
