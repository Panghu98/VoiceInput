import Foundation
import VoiceInputCore

private enum ProbeError: Error {
    case assertion(String), synthesisFailed(String), invalidWave, unexpectedConfiguration
}

private final class UsageBox<Value> {
    private let lock = NSLock()
    private var stored: [Value] = []
    func append(_ value: Value) { lock.lock(); defer { lock.unlock() }; stored.append(value) }
    var values: [Value] { lock.lock(); defer { lock.unlock() }; return stored }
}

private final class FixtureProtocol: URLProtocol {
    static var body = Data()
    static var status = 200
    static var failure: URLError?
    static var lastModelID: String?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        var payload = request.httpBody
        if payload == nil, let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while true {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            payload = data
        }
        if let payload, let object = try? JSONSerialization.jsonObject(with: payload) as? [String: Any] {
            Self.lastModelID = object["model"] as? String
        } else { Self.lastModelID = nil }
        if let failure = Self.failure { client?.urlProtocol(self, didFailWithError: failure); return }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main
struct ModelUsageClientTests {
    static func require(_ condition: Bool, _ message: String) throws {
        if !condition { throw ProbeError.assertion(message) }
    }

    @MainActor
    static func main() async {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInputUsageProbe.\(UUID())")
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: root) }
            let arguments = CommandLine.arguments
            if arguments.contains("--live") {
                guard let index = arguments.firstIndex(of: "--config"), arguments.indices.contains(index + 1) else {
                    throw ProbeError.unexpectedConfiguration
                }
                let configuration = try JSONDecoder().decode(LocalModelConfiguration.self,
                    from: Data(contentsOf: URL(fileURLWithPath: arguments[index + 1])))
                try await live(configuration, root: root)
            } else {
                try await fixtures(root: root)
            }
        } catch {
            // Never print a response, key, transcript, or arbitrary error description.
            print("FAILED category=\(RealtimeASRClient.errorCategory(error))")
            exit(1)
        }
    }

    static func fixtures(root: URL) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [FixtureProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = RewriteClient(session: session, diagnosticLog: DiagnosticLog(fileURL: root.appendingPathComponent("diagnostic.log")))
        let model = RewriteModelConnectionConfiguration(model: .doubaoSeed20Mini,
            baseURL: "https://fixture.invalid/v3", apiKey: "synthetic")
        let usage: [String: Int] = ["prompt_tokens": 12, "completion_tokens": 7, "total_tokens": 19]
        let content = "{\"rewritten_text\":\"合成测试\",\"removed_tokens\":[],\"grammar_valid\":true,\"grammar_issues\":[]}"
        var count = 0
        for code in [RewriteModel.doubaoSeed20Mini, RewriteModel(modelID: "vendor/custom-model:latest")] {
          var selected = model
          selected.model = code
          for scenario in ["valid", "invalid-content", "missing-usage", "http-error", "timeout", "cancelled"] {
            FixtureProtocol.status = scenario == "http-error" ? 500 : 200
            FixtureProtocol.failure = scenario == "timeout" ? URLError(.timedOut) : (scenario == "cancelled" ? URLError(.cancelled) : nil)
            var object: [String: Any] = ["choices": [["message": ["content": scenario == "invalid-content" ? "not-json" : content]]]]
            if ["valid", "invalid-content"].contains(scenario) { object["usage"] = usage }
            FixtureProtocol.body = try JSONSerialization.data(withJSONObject: object)
            let box = UsageBox<LLMTokenUsage?>()
            do { _ = try await client.process(configuration: selected, rawText: "合成测试", preferences: .default, onUsage: box.append) }
            catch { try require(!["valid", "missing-usage"].contains(scenario), "unexpected-content-error") }
            try require(FixtureProtocol.lastModelID == code.rawValue, "custom-model-must-reach-transport")
            try require(box.values.count == 1, "usage-must-be-recorded-once")
            if ["valid", "invalid-content"].contains(scenario) {
                try require(box.values[0]?.total == 19, "known-usage-retained")
            } else { try require(box.values[0] == nil, "unknown-not-zero") }
            count += 1
          }
        }
        FixtureProtocol.failure = nil
        FixtureProtocol.status = 200
        FixtureProtocol.body = try JSONSerialization.data(withJSONObject: ["usage": usage])
        let box = UsageBox<LLMTokenUsage?>()
        do {
            try await ModelConnectionValidator(session: session).validate(stage: .rewrite, baseURL: model.baseURL,
                modelID: model.model.rawValue, apiKey: model.apiKey, onUsage: box.append)
            throw ProbeError.assertion("validation-content-should-fail")
        } catch is ModelConnectionValidationError {}
        try require(box.values.count == 1 && box.values[0]?.total == 19, "validation-records-before-parsing")
        print("Client fixtures: \(count + 1) passed; network calls: 0")
    }

    @MainActor
    static func live(_ configuration: LocalModelConfiguration, root: URL) async throws {
        try require(configuration.asr.model == .doubaoSeedASRRealtime
            && configuration.asr.baseURL == ASRModel.doubaoSeedASRRealtime.defaultBaseURL
            && configuration.rewrite.model == .doubaoSeed20Mini
            && configuration.rewrite.baseURL == RewriteModel.doubaoSeed20Mini.defaultBaseURL
            && !configuration.asr.apiKey.isEmpty && !configuration.rewrite.apiKey.isEmpty, "configuration-changed")
        var manual = configuration
        manual.asr.model = ASRModel(modelID: configuration.asr.model.rawValue,
                                   protocolKind: configuration.asr.model.protocolKind)
        manual.rewrite.model = RewriteModel(modelID: configuration.rewrite.model.rawValue)
        let configuration = try JSONDecoder().decode(LocalModelConfiguration.self, from: JSONEncoder().encode(manual))
        let production = LocalDailyModelUsageStore.productionFileURL
        let before = try? Data(contentsOf: production)
        let store = LocalDailyModelUsageStore(fileURL: root.appendingPathComponent("isolated-usage.json"))
        let log = DiagnosticLog(fileURL: root.appendingPathComponent("isolated.log"))
        let started = Date()
        var report: [String: Any] = ["scope": "manual model values and actual clients, one request per stage, isolated statistics",
                                   "manualConfigurationRoundTrip": configuration == manual]
        let pcm = try generateTestPCM(in: root)
        let audioSeconds = Double(pcm.count) / 32_000
        let asr = RealtimeASRClient(diagnosticLog: log)
        let asrBox = UsageBox<Double?>()
        asr.onUsage = asrBox.append
        let asrStart = Date()
        do {
            try asr.start(configuration: configuration.asr)
            for offset in stride(from: 0, to: pcm.count, by: 6_400) {
                asr.append(pcm.subdata(in: offset..<min(offset + 6_400, pcm.count)))
            }
            let transcript = try await asr.finish()
            for _ in 0..<100 where asrBox.values.isEmpty { try await Task.sleep(nanoseconds: 10_000_000) }
            let values = asrBox.values
            try require(values.count == 1, "asr-usage-once")
            guard let duration = values.first.flatMap({ $0 }) else { throw ProbeError.assertion("asr-duration-missing") }
            try require(abs(duration - audioSeconds) < 0.25, "asr-duration-unit")
            let matched = transcript.contains("今天") && transcript.contains("下午")
                && (transcript.contains("三点") || transcript.contains("3点")) && transcript.contains("开会")
            try require(matched, "fixed-phrase-mismatch")
            try store.record(stage: .asr, modelID: configuration.asr.model.rawValue, audioSeconds: duration)
            report["asr"] = ["passed": true, "pcmSeconds": audioSeconds, "reportedSeconds": duration,
                             "usageCallbacks": values.count, "phraseMatched": matched, "seconds": Date().timeIntervalSince(asrStart)]
        } catch {
            asr.cancel()
            report["asr"] = ["passed": false, "category": RealtimeASRClient.errorCategory(error),
                             "seconds": Date().timeIntervalSince(asrStart)]
        }
        let llm = RewriteClient(diagnosticLog: log)
        let llmBox = UsageBox<LLMTokenUsage?>()
        let llmStart = Date()
        do {
            let result = try await llm.process(configuration: configuration.rewrite, rawText: "今天下午三点开会",
                preferences: ProductPreferences(writingMode: .rewrite, dictionaryWords: [], historyEnabled: false), onUsage: llmBox.append)
            try require(!result.rewrittenText.isEmpty && llmBox.values.count == 1, "llm-response")
            guard let usage = llmBox.values.first.flatMap({ $0 }) else { throw ProbeError.assertion("llm-usage-missing") }
            try require(usage.isValid && usage.total > 0, "llm-token-values")
            try store.record(stage: .llm, modelID: configuration.rewrite.model.rawValue, tokens: usage)
            report["llm"] = ["passed": true, "input": usage.input, "output": usage.output, "total": usage.total,
                             "usageCallbacks": llmBox.values.count, "seconds": Date().timeIntervalSince(llmStart)]
        } catch {
            report["llm"] = ["passed": false, "category": RealtimeASRClient.errorCategory(error),
                             "seconds": Date().timeIntervalSince(llmStart)]
        }
        let snapshot = try store.snapshot()
        let isolated = before == (try? Data(contentsOf: production))
        report["productionUnchanged"] = isolated
        report["isolatedModels"] = snapshot.models.count
        report["totalSeconds"] = Date().timeIntervalSince(started)
        report["cleanup"] = "temporary audio, logs and statistics removed on exit"
        print(String(decoding: try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted]), as: UTF8.self))
        try require(isolated && snapshot.models.count == 2, "live-integration-incomplete")
    }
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

