import Darwin
import Foundation
import VoiceInputCore

private enum ProbeError: LocalizedError {
    case usage
    case missingAPIKey
    case synthesisFailed(String)
    case invalidWave
    case unexpectedMessage
    case serverRejected(UInt32)
    case emptyFinalTranscript
    case finalTranscriptTimedOut

    var errorDescription: String? {
        switch self {
        case .usage:
            "用法：VoiceInputDoubaoASRIntegrationTests (--env <.env.integration.local> | --config <model-config.json>)"
        case .missingAPIKey:
            "未配置 VOICEINPUT_DOUBAO_ASR_API_KEY"
        case .synthesisFailed(let tool):
            "固定非敏感测试音频生成失败：\(tool)"
        case .invalidWave:
            "测试音频不是 16 kHz、16-bit、单声道 PCM WAVE"
        case .unexpectedMessage:
            "豆包 ASR 返回了无法识别的 WebSocket 消息"
        case .serverRejected(let code):
            "豆包 ASR 拒绝会话，错误码 \(code)"
        case .emptyFinalTranscript:
            "豆包 ASR 返回了空的最终转写"
        case .finalTranscriptTimedOut:
            "等待豆包 ASR 最终转写超时"
        }
    }
}

private struct LocalModelConfiguration: Decodable {
    struct ASRStage: Decodable {
        let apiKey: String
    }

    let asr: ASRStage
}

private struct ProbeMetrics {
    let audioBytes: Int
    let packetCount: Int
    let partialCount: Int
    let finalCharacters: Int
    let firstResponseMilliseconds: Int64
    let totalMilliseconds: Int64
}

private func elapsedMilliseconds(since start: ContinuousClock.Instant) -> Int64 {
    let duration = start.duration(to: .now)
    return Int64(duration.components.seconds) * 1_000
        + Int64(duration.components.attoseconds / 1_000_000_000_000_000)
}

private func loadAPIKeyFromArguments() throws -> String {
    let arguments = Array(CommandLine.arguments.dropFirst()).filter { $0 != "--" }
    if let index = arguments.firstIndex(of: "--env"), arguments.indices.contains(index + 1) {
        return try loadAPIKey(from: arguments[index + 1])
    }
    if let index = arguments.firstIndex(of: "--config"), arguments.indices.contains(index + 1) {
        let data = try Data(contentsOf: URL(fileURLWithPath: arguments[index + 1]))
        let apiKey = try JSONDecoder().decode(LocalModelConfiguration.self, from: data).asr.apiKey
        guard !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ProbeError.missingAPIKey
        }
        return apiKey
    }
    throw ProbeError.usage
}

private func loadAPIKey(from path: String) throws -> String {
    let contents = try String(contentsOfFile: path, encoding: .utf8)
    for rawLine in contents.split(whereSeparator: \Character.isNewline) {
        var line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !line.hasPrefix("#") else { continue }
        if line.hasPrefix("export ") { line.removeFirst("export ".count) }
        guard let separator = line.firstIndex(of: "=") else { continue }
        let key = line[..<separator].trimmingCharacters(in: .whitespaces)
        guard key == "VOICEINPUT_DOUBAO_ASR_API_KEY" else { continue }
        var value = line[line.index(after: separator)...].trimmingCharacters(in: .whitespaces)
        if value.count >= 2,
           (value.hasPrefix("\"") && value.hasSuffix("\"") || value.hasPrefix("'") && value.hasSuffix("'")) {
            value.removeFirst()
            value.removeLast()
        }
        guard !value.isEmpty else { throw ProbeError.missingAPIKey }
        return value
    }
    throw ProbeError.missingAPIKey
}

private func runProcess(_ executable: String, arguments: [String]) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw ProbeError.synthesisFailed(URL(fileURLWithPath: executable).lastPathComponent)
    }
}

private func generateTestPCM(in directory: URL) throws -> Data {
    let aiffURL = directory.appendingPathComponent("fixed-test-speech.aiff")
    let waveURL = directory.appendingPathComponent("fixed-test-speech.wav")
    try runProcess(
        "/usr/bin/say",
        arguments: ["-v", "Tingting", "-o", aiffURL.path, "今天下午三点开会"]
    )
    try runProcess(
        "/usr/bin/afconvert",
        arguments: [
            "-f", "WAVE",
            "-d", "LEI16@16000",
            "-c", "1",
            aiffURL.path,
            waveURL.path,
        ]
    )
    return try parsePCMData(from: Data(contentsOf: waveURL))
}

private func parsePCMData(from wave: Data) throws -> Data {
    let bytes = [UInt8](wave)
    guard
        bytes.count >= 12,
        String(bytes: bytes[0..<4], encoding: .ascii) == "RIFF",
        String(bytes: bytes[8..<12], encoding: .ascii) == "WAVE"
    else { throw ProbeError.invalidWave }

    func uint16(at offset: Int) -> UInt16 {
        UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
    }
    func uint32(at offset: Int) -> UInt32 {
        UInt32(bytes[offset])
            | (UInt32(bytes[offset + 1]) << 8)
            | (UInt32(bytes[offset + 2]) << 16)
            | (UInt32(bytes[offset + 3]) << 24)
    }

    var offset = 12
    var hasExpectedFormat = false
    var pcm: Data?
    while offset + 8 <= bytes.count {
        let identifier = String(bytes: bytes[offset..<(offset + 4)], encoding: .ascii)
        let size = Int(uint32(at: offset + 4))
        let payloadOffset = offset + 8
        guard size >= 0, payloadOffset + size <= bytes.count else { throw ProbeError.invalidWave }
        if identifier == "fmt ", size >= 16 {
            hasExpectedFormat = uint16(at: payloadOffset) == 1
                && uint16(at: payloadOffset + 2) == 1
                && uint32(at: payloadOffset + 4) == 16_000
                && uint16(at: payloadOffset + 14) == 16
        } else if identifier == "data" {
            pcm = Data(bytes[payloadOffset..<(payloadOffset + size)])
        }
        offset = payloadOffset + size + (size % 2)
    }
    guard hasExpectedFormat, let pcm, !pcm.isEmpty else { throw ProbeError.invalidWave }
    return pcm
}

private func messageData(_ message: URLSessionWebSocketTask.Message) throws -> Data {
    switch message {
    case .data(let data): data
    case .string(let text): Data(text.utf8)
    @unknown default: throw ProbeError.unexpectedMessage
    }
}

private func receive(
    from task: URLSessionWebSocketTask,
    timeoutSeconds: UInt64
) async throws -> URLSessionWebSocketTask.Message {
    try await withThrowingTaskGroup(of: URLSessionWebSocketTask.Message.self) { group in
        group.addTask { try await task.receive() }
        group.addTask {
            try await Task.sleep(nanoseconds: timeoutSeconds * 1_000_000_000)
            throw ProbeError.finalTranscriptTimedOut
        }
        guard let first = try await group.next() else { throw ProbeError.finalTranscriptTimedOut }
        group.cancelAll()
        return first
    }
}

private func runProbe(apiKey: String, pcm: Data) async throws -> ProbeMetrics {
    let configuration = ASRModelConnectionConfiguration(
        model: .doubaoSeedASRRealtime,
        baseURL: ASRModel.doubaoSeedASRRealtime.defaultBaseURL,
        apiKey: apiKey
    )
    let request = try ModelValidationRequestBuilder.asrRequest(
        baseURL: configuration.baseURL,
        model: configuration.model,
        apiKey: configuration.apiKey
    )
    let sessionConfiguration = URLSessionConfiguration.ephemeral
    sessionConfiguration.timeoutIntervalForRequest = 12
    sessionConfiguration.timeoutIntervalForResource = 20
    let session = URLSession(configuration: sessionConfiguration)
    defer { session.invalidateAndCancel() }
    let task = session.webSocketTask(with: request)
    defer { task.cancel(with: .normalClosure, reason: nil) }

    let startedAt = ContinuousClock.now
    task.resume()
    try await task.send(.data(try DoubaoASRFrameBuilder.initialRequest()))
    let firstMessage = try await receive(from: task, timeoutSeconds: 12)
    let firstEvent = try DoubaoASRFrameParser.parse(messageData(firstMessage))
    if case .failed(let code, _) = firstEvent { throw ProbeError.serverRejected(code) }
    let firstResponseMilliseconds = elapsedMilliseconds(since: startedAt)

    let packetSize = 3_200
    let packetCount = Int(ceil(Double(pcm.count) / Double(packetSize)))
    for packetIndex in 0..<packetCount {
        let lowerBound = packetIndex * packetSize
        let upperBound = min(lowerBound + packetSize, pcm.count)
        let isFinal = packetIndex == packetCount - 1
        try await task.send(.data(try DoubaoASRFrameBuilder.audioPacket(
            Data(pcm[lowerBound..<upperBound]),
            isFinal: isFinal
        )))
        if !isFinal { try await Task.sleep(nanoseconds: 100_000_000) }
    }

    var partialCount = 0
    while true {
        let message = try await receive(from: task, timeoutSeconds: 20)
        switch try DoubaoASRFrameParser.parse(messageData(message)) {
        case .ready:
            continue
        case .partial(let text):
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { partialCount += 1 }
        case .completed(let text):
            let finalCharacters = text.trimmingCharacters(in: .whitespacesAndNewlines).count
            guard finalCharacters > 0 else { throw ProbeError.emptyFinalTranscript }
            return ProbeMetrics(
                audioBytes: pcm.count,
                packetCount: packetCount,
                partialCount: partialCount,
                finalCharacters: finalCharacters,
                firstResponseMilliseconds: firstResponseMilliseconds,
                totalMilliseconds: elapsedMilliseconds(since: startedAt)
            )
        case .failed(let code, _):
            throw ProbeError.serverRejected(code)
        }
    }
}

private func main() async throws {
    let apiKey = try loadAPIKeyFromArguments()
    let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("voiceinput-doubao-asr-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temporaryDirectory) }

    let pcm = try generateTestPCM(in: temporaryDirectory)
    print("API-013 输入：固定非敏感合成语音；16 kHz PCM；audio_bytes=\(pcm.count)")
    print("API-013 预期：真实握手、初始化响应、非空最终转写；不输出密钥、音频或正文")
    let metrics = try await runProbe(apiKey: apiKey, pcm: pcm)
    print("✓ API-013 初始化响应 \(metrics.firstResponseMilliseconds) ms")
    print("✓ API-013 packets=\(metrics.packetCount) partial_events=\(metrics.partialCount)")
    print("✓ API-013 final_characters=\(metrics.finalCharacters) total=\(metrics.totalMilliseconds) ms")
    print("✓ API-013 临时音频已安排清理；未输出密钥或转写正文")
}

Task {
    do {
        try await main()
        Darwin.exit(EXIT_SUCCESS)
    } catch {
        let message = (error as? LocalizedError)?.errorDescription ?? "未知错误"
        FileHandle.standardError.write(Data("✗ API-013 \(message)\n".utf8))
        Darwin.exit(EXIT_FAILURE)
    }
}
dispatchMain()
