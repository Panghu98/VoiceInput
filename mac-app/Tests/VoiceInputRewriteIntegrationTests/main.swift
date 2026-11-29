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
    let iterations: Int
}

private struct ProbeResponse {
    let httpStatus: Int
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
    case invalidHTTPResponse
    case httpStatus(Int)
    case invalidResponseSchema
    case reasoningPresent
    case protectedTokenMissing
    case protectedTokenOrder
    case invalidFormatting(FormattingKind)
    case performanceTarget(p50: Int64, p95: Int64)

    var errorDescription: String? {
        switch self {
        case .usage:
            "用法：VoiceInputRewriteIntegrationTests --config <model-config.json> --env <.env.integration.local> [--expected-model <model-id>] [--formatting-cases] [--iterations <1...100>]"
        case .invalidConfiguration:
            "改写配置不完整或端点无效"
        case .unexpectedModel(let expected, let actual):
            "改写模型不匹配：expected=\(expected) actual=\(actual)"
        case .invalidEnvironment(let key):
            "集成测试变量未配置：\(key)"
        case .invalidIterations:
            "性能测试次数需要是 1 到 100 的整数"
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
        case .invalidFormatting(let kind):
            "改写结果未满足 \(kind.rawValue) 结构约束"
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
    guard
        let configIndex = values.firstIndex(of: "--config"),
        let environmentIndex = values.firstIndex(of: "--env"),
        values.indices.contains(configIndex + 1),
        values.indices.contains(environmentIndex + 1)
    else { throw IntegrationProbeError.usage }
    let expectedModel: String?
    if let expectedIndex = values.firstIndex(of: "--expected-model"), values.indices.contains(expectedIndex + 1) {
        expectedModel = values[expectedIndex + 1]
    } else {
        expectedModel = nil
    }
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
    return ProbeArguments(
        config: values[configIndex + 1],
        environment: values[environmentIndex + 1],
        expectedModel: expectedModel,
        formattingCases: values.contains("--formatting-cases"),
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

private func executeProbe(
    configuration: LocalModelConfiguration.RewriteStage,
    input: String,
    protectedTokens: [String],
    session: URLSession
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
        dictionaryWords: []
    )
    guard let requestBody = request.httpBody,
          let body = try JSONSerialization.jsonObject(with: requestBody) as? [String: Any]
    else { throw IntegrationProbeError.requestContract }
    switch model.requestProtocol {
    case .doubaoChatCompletions:
        guard
            (body["thinking"] as? [String: Any])?["type"] as? String == "disabled",
            body["enable_thinking"] == nil
        else { throw IntegrationProbeError.requestContract }
    case .qwenChatCompletions:
        guard body["enable_thinking"] as? Bool == false, body["thinking"] == nil else {
            throw IntegrationProbeError.requestContract
        }
    }

    let startedAt = ContinuousClock.now
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw IntegrationProbeError.invalidHTTPResponse }
    guard (200...299).contains(http.statusCode) else { throw IntegrationProbeError.httpStatus(http.statusCode) }

    guard
        let envelope = try JSONSerialization.jsonObject(with: data) as? [String: Any],
        let choices = envelope["choices"] as? [[String: Any]],
        let message = choices.first?["message"] as? [String: Any],
        let content = message["content"] as? String,
        let contentData = content.data(using: .utf8),
        let resultObject = try JSONSerialization.jsonObject(with: contentData) as? [String: Any]
    else {
        print("API 响应诊断：envelope/message/content 或 JSON 对象结构无效；未输出正文")
        throw IntegrationProbeError.invalidResponseSchema
    }
    func sanitizedJSONType(_ value: Any?) -> String {
        guard let value else { return "missing" }
        switch value {
        case is String: return "string"
        case is Bool: return "bool"
        case is [Any]: return "array"
        case is [String: Any]: return "object"
        case is NSNull: return "null"
        case is NSNumber: return "number"
        default: return "other"
        }
    }
    let fieldTypes = [
        "rewritten_text": sanitizedJSONType(resultObject["rewritten_text"]),
        "removed_tokens": sanitizedJSONType(resultObject["removed_tokens"]),
        "grammar_valid": sanitizedJSONType(resultObject["grammar_valid"]),
        "grammar_issues": sanitizedJSONType(resultObject["grammar_issues"]),
    ]
    guard
        let rawRewrittenText = resultObject["rewritten_text"] as? String,
        !rawRewrittenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        let removedTokens = resultObject["removed_tokens"] as? [Any],
        removedTokens.allSatisfy({ $0 is String }),
        resultObject["grammar_valid"] is Bool,
        let grammarIssues = resultObject["grammar_issues"] as? [Any],
        grammarIssues.allSatisfy({ $0 is String })
    else {
        print("API 响应诊断：content_chars=\(content.count) keys=\(resultObject.keys.sorted()) field_types=\(fieldTypes)；未输出正文")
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
    let session = makeProbeSession()
    defer { session.invalidateAndCancel() }
    print("\(caseID) 输入：model=\(configuration.model) chars=\(input.count) protected=\(protectedTokens.count)")
    print("\(caseID) 预期：HTTP 2xx；四字段 JSON；reasoning 为空；全部保护词保留")
    let response = try await executeProbe(
        configuration: configuration,
        input: input,
        protectedTokens: protectedTokens,
        session: session
    )
    print("✓ \(caseID) HTTP \(response.httpStatus)")
    print("✓ \(caseID) 请求使用模型对应的关闭思考字段")
    print("✓ \(caseID) 四字段结构与生产解析通过")
    print("✓ \(caseID) reasoning_tokens=\(response.reasoningTokens.map(String.init) ?? "未返回")")
    print("✓ \(caseID) 保护词 \(protectedTokens.count)/\(protectedTokens.count) 保留且顺序不变")
    print("✓ \(caseID) 通过，总耗时 \(response.durationMilliseconds) ms；未输出密钥、原始正文或改写正文")
}

private func percentile(_ percentage: Int, values: [Int64]) -> Int64 {
    let sorted = values.sorted()
    let nearestRank = max(1, (sorted.count * percentage + 99) / 100)
    return sorted[nearestRank - 1]
}

private func makeProbeSession() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.timeoutIntervalForRequest = 20
    configuration.timeoutIntervalForResource = 20
    return URLSession(configuration: configuration)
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
    let session = makeProbeSession()
    defer { session.invalidateAndCancel() }
    let totalStartedAt = ContinuousClock.now
    var durations: [Int64] = []
    durations.reserveCapacity(iterations)
    for index in 1...iterations {
        let response = try await executeProbe(
            configuration: configuration,
            input: input,
            protectedTokens: protectedTokens,
            session: session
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
    let session = makeProbeSession()
    defer { session.invalidateAndCancel() }
    let totalStartedAt = ContinuousClock.now
    for formattingCase in cases {
        let input = try requireText(from: environment, key: formattingCase.textKey)
        let protectedTokens = try tokens(from: environment, key: formattingCase.tokensKey)
        let expectedLeadIn = try formattingCase.leadInKey.map { try requireText(from: environment, key: $0) }
        print("API-004 输入：kind=\(formattingCase.kind.rawValue) model=\(configuration.model) chars=\(input.count) protected=\(protectedTokens.count)")
        let response = try await executeProbe(
            configuration: configuration,
            input: input,
            protectedTokens: protectedTokens,
            session: session
        )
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

do {
    let paths = try parseArguments()
    let requestedCaseID = paths.formattingCases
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
    Task {
        do {
            let configuration = try loadConfiguration(paths)
            let environment = try loadEnvironment(at: paths.environment)
            if paths.formattingCases {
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
            fputs("✗ \(requestedCaseID) \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }
    dispatchMain()
} catch {
    let requestedCaseID = CommandLine.arguments.contains("--formatting-cases")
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
    fputs("✗ \(requestedCaseID) \(error.localizedDescription)\n", stderr)
    exit(2)
}
