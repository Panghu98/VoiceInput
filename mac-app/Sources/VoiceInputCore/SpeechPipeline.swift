import Foundation

public enum ASRServerEvent: Equatable, Sendable {
    case sessionCreated
    case sessionUpdated
    case partial(String)
    case completed(String)
    case finished
    case failed(String)
    case ignored
}

public enum ASRServerEventParser {
    public static func parse(_ data: Data) throws -> ASRServerEvent {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SpeechPipelineError.invalidASREvent
        }
        switch object["type"] as? String {
        case "session.created":
            return .sessionCreated
        case "session.updated":
            return .sessionUpdated
        case "conversation.item.input_audio_transcription.text":
            let text = object["text"] as? String ?? ""
            let stash = object["stash"] as? String ?? ""
            return .partial(text + stash)
        case "conversation.item.input_audio_transcription.completed":
            return .completed(object["transcript"] as? String ?? "")
        case "session.finished":
            return .finished
        case "error":
            let error = object["error"] as? [String: Any]
            return .failed(error?["message"] as? String ?? "语音识别服务返回错误")
        default:
            return .ignored
        }
    }
}

public enum ASRSessionValidationDecision: Equatable, Sendable {
    case waiting
    case succeeded
    case failed
}

public enum ASRSessionValidationGate {
    public static func decision(for event: ASRServerEvent) -> ASRSessionValidationDecision {
        switch event {
        case .sessionCreated, .ignored, .partial, .completed:
            return .waiting
        case .sessionUpdated:
            return .succeeded
        case .finished, .failed:
            return .failed
        }
    }
}

public enum QwenRealtimeASRMessageBuilder {
    public static func sessionUpdate(eventID: String = UUID().uuidString) throws -> String {
        try encode([
            "event_id": eventID,
            "type": "session.update",
            "session": [
                "input_audio_format": "pcm",
                "sample_rate": 16_000,
                "input_audio_transcription": ["language": "zh"],
                "turn_detection": NSNull(),
            ],
        ])
    }

    public static func audioAppend(_ pcmData: Data, eventID: String = UUID().uuidString) throws -> String {
        try encode([
            "event_id": eventID,
            "type": "input_audio_buffer.append",
            "audio": pcmData.base64EncodedString(),
        ])
    }

    public static func commit(eventID: String = UUID().uuidString) throws -> String {
        try encode(["event_id": eventID, "type": "input_audio_buffer.commit"])
    }

    public static func finish(eventID: String = UUID().uuidString) throws -> String {
        try encode(["event_id": eventID, "type": "session.finish"])
    }

    private static func encode(_ object: [String: Any]) throws -> String {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        return String(decoding: data, as: UTF8.self)
    }
}

public enum QwenRealtimeASRSendAction: Equatable, Sendable {
    case audio(Data)
    case commit
    case finish
}

public struct QwenRealtimeASRSendGate: Sendable {
    public private(set) var isSessionReady = false
    public private(set) var bufferedChunkCount = 0

    private var bufferedAudio: [Data] = []
    private var hasRequestedFinish = false

    public init() {}

    public mutating func append(_ pcmData: Data) -> [QwenRealtimeASRSendAction] {
        guard !pcmData.isEmpty, !hasRequestedFinish else { return [] }
        if isSessionReady {
            return [.audio(pcmData)]
        }
        bufferedAudio.append(pcmData)
        bufferedChunkCount = bufferedAudio.count
        return []
    }

    public mutating func requestFinish() -> [QwenRealtimeASRSendAction] {
        guard !hasRequestedFinish else { return [] }
        hasRequestedFinish = true
        return drainIfPossible()
    }

    public mutating func markSessionUpdated() -> [QwenRealtimeASRSendAction] {
        guard !isSessionReady else { return [] }
        isSessionReady = true
        return drainIfPossible()
    }

    private mutating func drainIfPossible() -> [QwenRealtimeASRSendAction] {
        guard isSessionReady else { return [] }
        var actions = bufferedAudio.map(QwenRealtimeASRSendAction.audio)
        bufferedAudio.removeAll(keepingCapacity: false)
        bufferedChunkCount = 0
        if hasRequestedFinish {
            actions.append(.commit)
            actions.append(.finish)
        }
        return actions
    }
}

public struct GrammarInputValidation: Equatable, Sendable {
    public var isValid: Bool
    public var message: String?
}

public enum GrammarInputValidator {
    public static func validate(_ rawText: String) -> GrammarInputValidation {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            return GrammarInputValidation(isValid: false, message: "没有识别到可处理的文字")
        }
        guard text.count <= 20_000 else {
            return GrammarInputValidation(isValid: false, message: "单次转写超过 20000 字，请缩短后重试")
        }
        let forbidden = text.unicodeScalars.contains { scalar in
            CharacterSet.controlCharacters.contains(scalar) && scalar != "\n" && scalar != "\t"
        }
        guard !forbidden else {
            return GrammarInputValidation(isValid: false, message: "转写包含无法处理的控制字符")
        }
        return GrammarInputValidation(isValid: true, message: nil)
    }
}

public enum LeadingSpeechFillerSanitizer {
    private static let leadingFillers = try! NSRegularExpression(
        pattern: #"^\s*(?:(?:嗯+|呃+|额+)(?=$|[\s，。！？、；：,.!?;:…])[\s，。！？、；：,.!?;:…]*)+"#
    )

    public static func sanitize(_ rawText: String) -> String {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = leadingFillers.firstMatch(in: text, range: fullRange),
              match.range.location == 0,
              let range = Range(match.range, in: text)
        else { return text }
        return String(text[range.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct RewriteResult: Equatable, Sendable {
    public var rewrittenText: String
    public var removedTokens: [String]
    public var grammarValid: Bool
    public var grammarIssues: [String]

    public init(
        rewrittenText: String,
        removedTokens: [String],
        grammarValid: Bool,
        grammarIssues: [String]
    ) {
        self.rewrittenText = rewrittenText
        self.removedTokens = removedTokens
        self.grammarValid = grammarValid
        self.grammarIssues = grammarIssues
    }
}

public enum RewriteSemanticPreserver {
    private static let firstOrderedItem = try! NSRegularExpression(
        pattern: #"第\s*(?:一|1)\s*(?:点|项|条|个|步)(?=$|[\s，,、：:。！？!?；;])"#
    )
    private static let outputFirstOrderedItem = try! NSRegularExpression(
        pattern: #"(?m)(?:^|[\s：:。；;])[\t ]*(1[.．、\)）][\t ]*(?=[^\d]))"#
    )
    private static let lineNumericMarkers = try! NSRegularExpression(
        pattern: #"(?m)^([\t ]*)([1-9]\d*)[.．、\)）](?:[\t ]+(?=\S)|(?=[^\d\s]))"#
    )
    private static let inlineNumericMarkers = try! NSRegularExpression(
        pattern: #"(?:(?<=[。！？!?；;])[\t ]*|(?<=\S)[\t ]+(?=\d+[.．\)）][\t ]+\S))((?:[2-9]|[1-9]\d+))[.．、\)）](?:[\t ]+(?=\S)|(?=[^\d\s]))"#
    )
    private static let outputFirstBulletItem = try! NSRegularExpression(
        pattern: #"(?m)(?:^|[\s：:。；;])[\t ]*([-•·][\t ]+(?=\S))"#
    )
    private static let lineBulletMarkers = try! NSRegularExpression(
        pattern: #"(?m)^([\t ]*)[-•·][\t ]+(?=\S)"#
    )
    private static let inlineBulletMarkers = try! NSRegularExpression(
        pattern: #"(?:(?<=[。！？!?；;])[\t ]*|(?<=\S)[\t ]+)[-•·][\t ]+(?=\S)"#
    )
    private static let leadInTerminalCharacters = CharacterSet(
        charactersIn: " \t\r\n，,。.!！？；;：:"
    )

    public static func preserve(sourceText: String, result: RewriteResult) -> RewriteResult {
        let rewrittenText = result.rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rewrittenText.isEmpty else { return result }
        let fullRange = NSRange(rewrittenText.startIndex..<rewrittenText.endIndex, in: rewrittenText)
        if let leadIn = orderedListLeadIn(from: sourceText),
           let itemMatch = outputFirstOrderedItem.firstMatch(in: rewrittenText, range: fullRange),
           itemMatch.numberOfRanges > 1,
           let itemRange = Range(itemMatch.range(at: 1), in: rewrittenText) {
            let listText = canonicalOrderedList(
                String(rewrittenText[itemRange.lowerBound...])
            )
            return preservingResult(
                result,
                leadIn: leadIn,
                text: "\(leadIn)：\n\n\(listText)"
            )
        }

        if let leadIn = unorderedListLeadIn(from: sourceText),
           let itemMatch = outputFirstBulletItem.firstMatch(in: rewrittenText, range: fullRange),
           itemMatch.numberOfRanges > 1,
           let itemRange = Range(itemMatch.range(at: 1), in: rewrittenText) {
            let listText = canonicalBulletList(
                String(rewrittenText[itemRange.lowerBound...])
            )
            return preservingResult(
                result,
                leadIn: leadIn,
                text: "\(leadIn)：\n\n\(listText)"
            )
        }

        guard let leadIn = orderedListLeadIn(from: sourceText) else { return result }
        let preservedText = semanticKey(rewrittenText).contains(semanticKey(leadIn))
            ? rewrittenText
            : "\(leadIn)：\n\n\(rewrittenText)"
        return preservingResult(result, leadIn: leadIn, text: preservedText)
    }

    private static func preservingResult(
        _ result: RewriteResult,
        leadIn: String,
        text: String
    ) -> RewriteResult {
        let leadInKey = semanticKey(leadIn)
        let removedTokens = result.removedTokens.filter { token in
            let tokenKey = semanticKey(token)
            return tokenKey.isEmpty || !leadInKey.contains(tokenKey)
        }
        return RewriteResult(
            rewrittenText: text,
            removedTokens: removedTokens,
            grammarValid: result.grammarValid,
            grammarIssues: result.grammarIssues
        )
    }

    private static func orderedListLeadIn(from sourceText: String) -> String? {
        let text = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard
            let marker = firstOrderedItem.firstMatch(in: text, range: fullRange),
            marker.range.location > 0,
            let markerRange = Range(marker.range, in: text)
        else { return nil }
        let leadIn = text[..<markerRange.lowerBound]
            .trimmingCharacters(in: leadInTerminalCharacters)
        guard semanticKey(leadIn).count >= 2 else { return nil }
        return leadIn
    }

    private static func unorderedListLeadIn(from sourceText: String) -> String? {
        let text = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let colon = text.firstIndex(where: { $0 == "：" || $0 == ":" }),
            colon > text.startIndex,
            colon < text.index(before: text.endIndex)
        else { return nil }
        let leadIn = text[..<colon]
            .trimmingCharacters(in: leadInTerminalCharacters)
        guard semanticKey(leadIn).count >= 2 else { return nil }
        return leadIn
    }

    private static func semanticKey(_ text: String) -> String {
        var value = ""
        for scalar in text.lowercased().unicodeScalars
        where CharacterSet.alphanumerics.contains(scalar) {
            value.unicodeScalars.append(scalar)
        }
        return value
    }

    private static func canonicalOrderedList(_ rawText: String) -> String {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstRange = NSRange(text.startIndex..<text.endIndex, in: text)
        text = lineNumericMarkers.stringByReplacingMatches(
            in: text,
            range: firstRange,
            withTemplate: "$1$2. "
        )
        let remainingRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return inlineNumericMarkers.stringByReplacingMatches(
            in: text,
            range: remainingRange,
            withTemplate: "\n$1. "
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func canonicalBulletList(_ rawText: String) -> String {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstRange = NSRange(text.startIndex..<text.endIndex, in: text)
        text = lineBulletMarkers.stringByReplacingMatches(
            in: text,
            range: firstRange,
            withTemplate: "$1- "
        )
        let remainingRange = NSRange(text.startIndex..<text.endIndex, in: text)
        return inlineBulletMarkers.stringByReplacingMatches(
            in: text,
            range: remainingRange,
            withTemplate: "\n- "
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public enum RewriteRequestBuilder {
    public static func request(
        baseURL: String,
        model: RewriteModel,
        apiKey: String,
        rawText: String,
        writingMode: WritingMode,
        grammarValidationEnabled: Bool,
        dictionaryWords: [String],
        systemPrompt: String? = nil
    ) throws -> URLRequest {
        let model = model.normalized
        guard model.isValid else { throw LocalModelConfigurationError.invalidModelID(.rewrite) }
        let validation = GrammarInputValidator.validate(rawText)
        guard validation.isValid else {
            throw SpeechPipelineError.invalidInput(validation.message ?? "输入无效")
        }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw SpeechPipelineError.missingAPIKey }
        guard let url = ModelEndpointConfiguration.chatCompletionsURL(baseURL) else {
            throw SpeechPipelineError.invalidRewriteURL
        }

        let grammarRule = grammarValidationEnabled
            ? "检查并修正明显语病、缺失助词和标点。"
            : "不要主动修正语法，只执行输出模式规则。"
        let dictionary = dictionaryWords.isEmpty ? "无" : dictionaryWords.joined(separator: "、")
        let verbatimPrompt = """
        你是中文语音输入整理器。请只处理下面这一次转写，严格保留原意；保留数字、否定、时间、专有名词和不确定语气，不补充事实。
        输出模式：尽量保留原词序和用词，只整理标点和明显连续重复。
        语法校验：\(grammarRule)
        内容排版：保持原声结构，不生成列表或重排段落。
        中英混合术语纠错：保持原声写法，不主动恢复或翻译英文术语。
        个人词典：\(dictionary)
        只返回 JSON 对象，字段必须是 rewritten_text、removed_tokens、grammar_valid、grammar_issues。
        rewritten_text 必须是字符串；removed_tokens 和 grammar_issues 必须是字符串数组，无内容时返回 []；grammar_valid 必须是布尔值。
        grammar_valid 表示原始转写是否无需语法修正；grammar_issues 只列实际修正点。
        原始转写：\(rawText)
        """
        let systemContent: String
        let userContent: String
        if writingMode == .rewrite {
            let instructions = RewritePromptConfiguration.normalized(systemPrompt) ?? RewritePromptConfiguration.defaultText
            let rewriteGrammarRule = grammarValidationEnabled
                ? "在执行上述整理规则的基础上，同时修正明显语病、缺失助词和标点。"
                : "仍执行上述整理与排版规则，但不额外修正语法。"
            systemContent = """
            \(instructions)

            处理 user 数据中的 raw_text。将 dictionary_words 作为疑似错词的优先候选，读音或拼写和实际用途均吻合时采用词条原样。中文译义不算读音命中：词典有 Terminal，“打开终端”仍写“打开终端”。缺少软件用途线索时不强配近音：词典有 Swift，“斯威夫特明天来访”仍写“斯威夫特明天来访”。
            语法校验：\(rewriteGrammarRule)
            只返回 JSON 对象，字段必须是 rewritten_text、removed_tokens、grammar_valid、grammar_issues。
            rewritten_text 必须是字符串；removed_tokens 和 grammar_issues 必须是字符串数组，无内容时返回 []；grammar_valid 必须是布尔值。
            grammar_valid 表示原始转写是否无需语法修正；grammar_issues 只列实际修正点。
            输出合法 JSON，不要使用 Markdown 代码块。
            """
            let inputData = try JSONSerialization.data(withJSONObject: [
                "raw_text": rawText,
                "dictionary_words": dictionaryWords,
            ] as [String: Any], options: [.sortedKeys])
            userContent = String(decoding: inputData, as: UTF8.self)
        } else {
            systemContent = "输出合法 JSON，不要使用 Markdown 代码块。"
            userContent = verbatimPrompt
        }
        var body: [String: Any] = [
            "model": model.rawValue,
            "messages": [
                ["role": "system", "content": systemContent],
                ["role": "user", "content": userContent],
            ],
            "stream": false,
        ]
        let requestProtocol = model.requestProtocol(for: baseURL)
        if requestProtocol != .openAIChatCompletions {
            body["response_format"] = ["type": "json_object"]
            body["temperature"] = 0
        }
        switch requestProtocol {
        case .doubaoChatCompletions:
            body["thinking"] = ["type": "disabled"]
        case .qwenChatCompletions:
            body["enable_thinking"] = false
        case .openAIChatCompletions:
            break
        }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("VoiceInput/1", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return request
    }

    public static func parseResponse(
        _ data: Data,
        sourceText: String? = nil
    ) throws -> RewriteResult {
        guard
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let choices = object["choices"] as? [[String: Any]],
            let message = choices.first?["message"] as? [String: Any],
            var content = message["content"] as? String
        else { throw SpeechPipelineError.invalidRewriteResponse }
        content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if content.hasPrefix("```"), let firstNewline = content.firstIndex(of: "\n") {
            content = String(content[content.index(after: firstNewline)...])
            if content.hasSuffix("```") { content.removeLast(3) }
        }
        guard
            let contentData = content.data(using: .utf8),
            let result = try JSONSerialization.jsonObject(with: contentData) as? [String: Any],
            let rewrittenText = result["rewritten_text"] as? String,
            !rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { throw SpeechPipelineError.invalidRewriteResponse }
        let parsedResult = RewriteResult(
            rewrittenText: rewrittenText,
            removedTokens: result["removed_tokens"] as? [String] ?? [],
            grammarValid: result["grammar_valid"] as? Bool ?? true,
            grammarIssues: result["grammar_issues"] as? [String] ?? []
        )
        guard let sourceText else { return parsedResult }
        return RewriteSemanticPreserver.preserve(sourceText: sourceText, result: parsedResult)
    }
}

public enum SpeechResultFactory {
    public static func make(
        rawText: String,
        preparedText: String? = nil,
        rewriteResult: RewriteResult?,
        writingMode: WritingMode,
        timestamp: Date = Date()
    ) -> InputHistoryEntry {
        let trimmedRaw = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrepared = (preparedText ?? rawText)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalText: String
        let removedTokens: [String]
        if writingMode == .rewrite, let rewriteResult,
           !rewriteResult.rewrittenText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            finalText = rewriteResult.rewrittenText
            removedTokens = rewriteResult.removedTokens
        } else {
            finalText = trimmedPrepared
            removedTokens = []
        }
        return InputHistoryEntry(
            id: UUID(),
            timestamp: timestamp,
            rewrittenText: finalText,
            rawText: trimmedRaw,
            removedTokens: removedTokens,
            writingMode: writingMode
        )
    }
}

public enum SpeechPipelineError: LocalizedError, Equatable {
    case invalidASREvent
    case invalidInput(String)
    case missingAPIKey
    case invalidRewriteURL
    case invalidRewriteResponse
    case emptyASRResult
    case timedOut

    public var errorDescription: String? {
        switch self {
        case .invalidASREvent: "语音识别返回了无法解析的事件"
        case .invalidInput(let message): message
        case .missingAPIKey: "模型 API Key 未配置"
        case .invalidRewriteURL: "改写模型地址无效"
        case .invalidRewriteResponse: "改写模型返回格式无效，已使用原声转写"
        case .emptyASRResult: "没有识别到文字，请重新说一遍"
        case .timedOut: "模型处理超时，请检查网络后重试"
        }
    }
}
