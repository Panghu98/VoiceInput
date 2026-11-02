import Foundation
import VoiceInputCore

final class RealtimeASRClient: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
    private enum MessageKind {
        case control
        case audio(bytes: Int)
    }

    private struct PendingMessage {
        let message: URLSessionWebSocketTask.Message
        let kind: MessageKind
    }

    var onTranscript: ((String) -> Void)?
    var onFailure: ((String) -> Void)?
    var onUsage: ((Double?) -> Void)?

    private let stateQueue = DispatchQueue(label: "com.panghu.voiceinput.asr-session")
    private let diagnosticLog: DiagnosticLog
    private let diagnosticSessionID = UUID().uuidString
    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var pendingMessages: [PendingMessage] = []
    private var protocolKind: ASRProtocolKind = .qwenRealtime
    private var qwenSendGate = QwenRealtimeASRSendGate()
    private var doubaoSendGate = DoubaoRealtimeASRSendGate()
    private var isDoubaoSessionReady = false
    private var isSending = false
    private var finalTranscript = ""
    private var partialTranscript = ""
    private var finishContinuation: CheckedContinuation<String, Error>?
    private var timeoutWorkItem: DispatchWorkItem?
    private var isClosed = false
    private var terminalError: Error?
    // These count client append calls. Legacy *_sent log aliases retain this meaning.
    private var audioChunkCount = 0
    private var audioByteCount = 0
    private var usage = ASRUsageAccumulator()
    private var hasLoggedFirstAudioSendStarted = false
    private var hasLoggedFirstAudioSend = false
    private var hasLoggedFirstTranscript = false
    private var startedAt = ContinuousClock.now

    init(diagnosticLog: DiagnosticLog = .shared) {
        self.diagnosticLog = diagnosticLog
        super.init()
    }

    func start(configuration: ASRModelConnectionConfiguration) throws {
        let request = try ModelValidationRequestBuilder.asrRequest(
            baseURL: configuration.baseURL,
            model: configuration.model,
            apiKey: configuration.apiKey
        )
        let sessionConfiguration = URLSessionConfiguration.ephemeral
        sessionConfiguration.timeoutIntervalForRequest = 15
        sessionConfiguration.timeoutIntervalForResource = 300
        let urlSession = URLSession(configuration: sessionConfiguration, delegate: self, delegateQueue: nil)
        let webSocketTask = urlSession.webSocketTask(with: request)
        stateQueue.sync {
            session = urlSession
            task = webSocketTask
            isClosed = false
            terminalError = nil
            protocolKind = configuration.model.protocolKind
            qwenSendGate = QwenRealtimeASRSendGate()
            doubaoSendGate = DoubaoRealtimeASRSendGate()
            isDoubaoSessionReady = false
            finalTranscript = ""
            partialTranscript = ""
            pendingMessages.removeAll()
            audioChunkCount = 0
            audioByteCount = 0
            usage = ASRUsageAccumulator()
            hasLoggedFirstAudioSendStarted = false
            hasLoggedFirstAudioSend = false
            hasLoggedFirstTranscript = false
            startedAt = .now
        }
        diagnosticLog.write(
            .info,
            component: "asr",
            event: "session.starting",
            metadata: [
                "session_id": diagnosticSessionID,
                "model": configuration.model.rawValue,
                "host": request.url?.host ?? "unknown",
                "path": request.url?.path ?? "unknown",
            ]
        )
        webSocketTask.resume()
        listen()
        if configuration.model.protocolKind == .qwenRealtime {
            enqueue(text: try QwenRealtimeASRMessageBuilder.sessionUpdate())
        }
    }

    func append(_ pcmData: Data) {
        guard !pcmData.isEmpty else { return }
        let appendedAt = ContinuousClock.now
        stateQueue.async { [weak self] in
            guard let self, !self.isClosed else { return }
            self.audioChunkCount += 1
            self.audioByteCount += pcmData.count
            if self.audioChunkCount == 1 {
                self.log(.info, "audio.first_appended", metadata: [
                    "duration_ms": String(self.startedAt.duration(to: appendedAt).milliseconds),
                    "bytes": String(pcmData.count),
                ])
            }
            switch self.protocolKind {
            case .qwenRealtime:
                self.enqueueQwenActionsLocked(self.qwenSendGate.append(pcmData))
            case .doubaoBigModel:
                self.enqueueDoubaoActionsLocked(self.doubaoSendGate.append(pcmData))
            }
        }
    }

    func finish() async throws -> String {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                stateQueue.async { [weak self] in
                    guard let self else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    guard !self.isClosed else {
                        continuation.resume(throwing: self.terminalError ?? CancellationError())
                        return
                    }
                    self.finishContinuation = continuation
                    switch self.protocolKind {
                    case .qwenRealtime:
                        self.enqueueQwenActionsLocked(self.qwenSendGate.requestFinish())
                    case .doubaoBigModel:
                        self.enqueueDoubaoActionsLocked(self.doubaoSendGate.requestFinish())
                    }
                    let timeout = DispatchWorkItem { [weak self] in
                        self?.finishLocked(.failure(SpeechPipelineError.timedOut))
                    }
                    self.timeoutWorkItem = timeout
                    self.stateQueue.asyncAfter(deadline: .now() + 20, execute: timeout)
                }
            }
        } onCancel: {
            cancel()
        }
    }

    func cancel() {
        stateQueue.async { [weak self] in
            self?.finishLocked(.failure(CancellationError()))
        }
    }

    private func listen() {
        task?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                self.handle(message)
                self.stateQueue.async { [weak self] in
                    guard let self, !self.isClosed else { return }
                    self.listen()
                }
            case .failure(let error):
                self.stateQueue.async { [weak self] in
                    self?.finishLocked(.failure(error))
                }
            }
        }
    }

    private func handle(_ message: URLSessionWebSocketTask.Message) {
        let data: Data
        switch message {
        case .data(let value): data = value
        case .string(let value): data = Data(value.utf8)
        @unknown default: return
        }
        stateQueue.async { [weak self] in
            guard let self, !self.isClosed else { return }
            do {
                switch self.protocolKind {
                case .qwenRealtime:
                    self.handleQwenLocked(try ASRServerEventParser.parse(data), rawData: data)
                case .doubaoBigModel:
                    let response = try DoubaoASRFrameParser.parseResponse(data)
                    self.usage.observe(milliseconds: response.audioDurationMilliseconds)
                    self.handleDoubaoLocked(response.event)
                }
            } catch {
                self.log(
                    .error,
                    "event.parse_failed",
                    metadata: DiagnosticErrorMetadata.make(
                        error: error,
                        category: Self.errorCategory(error),
                        safeMessage: "ASR 服务事件解析失败"
                    )
                )
                self.finishLocked(.failure(error))
            }
        }
    }

    private func handleQwenLocked(_ event: ASRServerEvent, rawData: Data) {
        switch event {
        case .sessionCreated:
            log(.info, "session.created")
        case .sessionUpdated:
            let bufferedChunkCount = qwenSendGate.bufferedChunkCount
            log(.info, "session.updated", metadata: ["buffered_chunks": String(bufferedChunkCount)])
            enqueueQwenActionsLocked(qwenSendGate.markSessionUpdated())
        case .partial(let text):
            publishTranscriptLocked(text, completed: false)
        case .completed(let text):
            publishTranscriptLocked(text, completed: true)
        case .finished:
            log(.info, "session.finished")
            let transcript = finalTranscript.isEmpty ? partialTranscript : finalTranscript
            finishLocked(
                transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? .failure(SpeechPipelineError.emptyASRResult)
                    : .success(transcript)
            )
        case .failed(let message):
            let error = SpeechPipelineError.invalidInput(message)
            log(
                .error,
                "session.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: "server_error",
                    safeMessage: "ASR 服务拒绝当前会话"
                )
            )
            finishLocked(.failure(error))
        case .ignored:
            log(.debug, "event.ignored", metadata: ["event_type": Self.eventType(from: rawData)])
        }
    }

    private func handleDoubaoLocked(_ event: DoubaoASRServerEvent) {
        if case .failed(let code, _) = event {
            // 服务错误帧不会让待发送的音频越过会话门禁。
            let error = SpeechPipelineError.invalidInput(
                "豆包 ASR 会话被服务拒绝，请检查模型、资源权限和 API Key"
            )
            log(
                .error,
                "session.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: "server_error",
                    safeMessage: "豆包 ASR 服务拒绝当前会话",
                    providerCode: String(code)
                )
            )
            finishLocked(.failure(error))
            return
        }
        markDoubaoSessionReadyLocked()
        switch DoubaoASRSessionDecision.decision(for: event) {
        case .ready:
            log(.info, "session.updated")
        case .transcript(let text):
            publishTranscriptLocked(text, completed: false)
        case .completed(let text):
            publishTranscriptLocked(text, completed: true)
            log(.info, "session.finished")
            finishLocked(.success(text))
        case .failed:
            let error = SpeechPipelineError.emptyASRResult
            log(
                .error,
                "session.failed",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: "empty_result",
                    safeMessage: "豆包 ASR 返回空的最终结果"
                )
            )
            finishLocked(.failure(error))
        case .ignored:
            log(.debug, "event.ignored", metadata: ["event_type": "doubao_empty_transcript"])
        }
    }

    private func markDoubaoSessionReadyLocked() {
        guard !isDoubaoSessionReady else { return }
        isDoubaoSessionReady = true
        enqueueDoubaoActionsLocked(doubaoSendGate.markSessionReady())
    }

    private func publishTranscriptLocked(_ text: String, completed: Bool) {
        if !hasLoggedFirstTranscript, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            hasLoggedFirstTranscript = true
            log(.info, "transcript.first_nonempty", metadata: [
                "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                "characters": String(text.count),
            ])
        }
        partialTranscript = text
        if completed { finalTranscript = text }
        log(
            completed ? .info : .debug,
            completed ? "transcript.completed" : "transcript.partial",
            metadata: ["characters": String(text.count)]
        )
        let preparedText = LeadingSpeechFillerSanitizer.sanitize(text)
        DispatchQueue.main.async { [weak self] in self?.onTranscript?(preparedText) }
    }

    private func enqueue(text: String) {
        stateQueue.async { [weak self] in self?.enqueueLocked(text: text) }
    }

    private func enqueueLocked(text: String, kind: MessageKind = .control) {
        guard !isClosed else { return }
        pendingMessages.append(PendingMessage(message: .string(text), kind: kind))
        sendNextLocked()
    }

    private func enqueueLocked(data: Data, kind: MessageKind = .control) {
        guard !isClosed else { return }
        pendingMessages.append(PendingMessage(message: .data(data), kind: kind))
        sendNextLocked()
    }

    private func enqueueQwenActionsLocked(_ actions: [QwenRealtimeASRSendAction]) {
        do {
            for action in actions {
                switch action {
                case .audio(let data):
                    enqueueLocked(text: try QwenRealtimeASRMessageBuilder.audioAppend(data), kind: .audio(bytes: data.count))
                case .commit:
                    enqueueLocked(text: try QwenRealtimeASRMessageBuilder.commit())
                case .finish:
                    enqueueLocked(text: try QwenRealtimeASRMessageBuilder.finish())
                    log(
                        .info,
                        "audio.finished",
                        metadata: [
                            "chunks_sent": String(audioChunkCount),
                            "bytes_sent": String(audioByteCount),
                            "chunks_appended": String(audioChunkCount),
                            "bytes_appended": String(audioByteCount),
                            "count_scope": "client_append",
                        ]
                    )
                }
            }
        } catch {
            finishLocked(.failure(error))
        }
    }

    private func enqueueDoubaoActionsLocked(_ actions: [DoubaoRealtimeASRSendAction]) {
        do {
            for action in actions {
                switch action {
                case .audio(let data, let isFinal):
                    enqueueLocked(data: try DoubaoASRFrameBuilder.audioPacket(data, isFinal: isFinal), kind: .audio(bytes: data.count))
                    if isFinal {
                        log(
                            .info,
                            "audio.finished",
                            metadata: [
                                "chunks_sent": String(audioChunkCount),
                                "bytes_sent": String(audioByteCount),
                                "chunks_appended": String(audioChunkCount),
                                "bytes_appended": String(audioByteCount),
                                "count_scope": "client_append",
                            ]
                        )
                    }
                }
            }
        } catch {
            finishLocked(.failure(error))
        }
    }

    private func sendNextLocked() {
        guard !isSending, !pendingMessages.isEmpty, let task else { return }
        isSending = true
        let message = pendingMessages.removeFirst()
        recordSendStartedLocked(kind: message.kind, at: .now)
        task.send(message.message) { [weak self] error in
            let completedAt = ContinuousClock.now
            self?.stateQueue.async { [weak self] in
                self?.handleSendCompletionLocked(error, kind: message.kind, completedAt: completedAt)
            }
        }
    }

    private func recordSendStartedLocked(kind: MessageKind, at startedSendingAt: ContinuousClock.Instant) {
        guard !isClosed, case .audio(let bytes) = kind, bytes > 0,
              !hasLoggedFirstAudioSendStarted else { return }
        hasLoggedFirstAudioSendStarted = true
        log(.info, "audio.first_send_started", metadata: [
            "duration_ms": String(startedAt.duration(to: startedSendingAt).milliseconds),
            "bytes": String(bytes),
            "send_scope": "urlsession_send_call",
        ])
    }

    private func handleSendCompletionLocked(_ error: Error?, kind: MessageKind, completedAt: ContinuousClock.Instant) {
        isSending = false
        guard !isClosed else { return }
        if let error {
            finishLocked(.failure(error))
            return
        }
        if case .audio(let bytes) = kind, bytes > 0, !hasLoggedFirstAudioSend {
            hasLoggedFirstAudioSend = true
            // URLSession completion does not acknowledge server receipt or recognition.
            log(.info, "audio.first_send_completed", metadata: [
                "duration_ms": String(startedAt.duration(to: completedAt).milliseconds),
                "bytes": String(bytes),
                "completion_scope": "urlsession_send_callback",
            ])
        }
        sendNextLocked()
    }

    private func finishLocked(_ result: Result<String, Error>) {
        guard !isClosed else { return }
        isClosed = true
        if audioByteCount > 0, let onUsage {
            // Capture the callback, so releasing the finished client cannot drop accounting.
            let seconds = usage.seconds
            DispatchQueue.main.async { onUsage(seconds) }
        }
        let shouldNotifyFailure: Bool
        if case .failure(let error) = result {
            terminalError = error
            shouldNotifyFailure = finishContinuation == nil && !(error is CancellationError)
            log(
                .error,
                "session.terminated",
                metadata: DiagnosticErrorMetadata.make(
                    error: error,
                    category: Self.errorCategory(error),
                    safeMessage: "ASR 会话异常终止"
                ).merging([
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                    "chunks_appended": String(audioChunkCount),
                    "bytes_appended": String(audioByteCount),
                ]) { current, _ in current }
            )
        } else {
            shouldNotifyFailure = false
            log(
                .info,
                "session.succeeded",
                metadata: [
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                    "chunks_appended": String(audioChunkCount),
                    "bytes_appended": String(audioByteCount),
                ]
            )
        }
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        pendingMessages.removeAll()
        let continuation = finishContinuation
        finishContinuation = nil
        task?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
        task = nil
        session = nil
        continuation?.resume(with: result)
        if shouldNotifyFailure, let error = terminalError {
            DispatchQueue.main.async { [weak self] in
                self?.onFailure?(Self.userFacingMessage(for: error))
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        stateQueue.async { [weak self] in
            guard let self, !self.isClosed else { return }
            self.log(.info, "websocket.opened")
            guard self.protocolKind == .doubaoBigModel else { return }
            do {
                self.enqueueLocked(data: try DoubaoASRFrameBuilder.initialRequest())
            } catch {
                self.finishLocked(.failure(error))
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error else { return }
        stateQueue.async { [weak self] in
            self?.finishLocked(.failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didCloseWith closeCode: URLSessionWebSocketTask.CloseCode,
        reason: Data?
    ) {
        stateQueue.async { [weak self] in
            self?.log(
                closeCode == .normalClosure ? .info : .error,
                "websocket.closed",
                metadata: [
                    "close_code": String(closeCode.rawValue),
                    "reason_present": reason?.isEmpty == false ? "true" : "false",
                ]
            )
        }
    }

    private func log(
        _ level: DiagnosticLogLevel,
        _ event: String,
        metadata: [String: String] = [:]
    ) {
        var values = metadata
        values["session_id"] = diagnosticSessionID
        diagnosticLog.write(level, component: "asr", event: event, metadata: values)
    }

    private static func eventType(from data: Data) -> String {
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type = object["type"] as? String
        else { return "unknown" }
        return type
    }

    static func errorCategory(_ error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain {
            return "posix_\(nsError.code)"
        }
        if let urlError = error as? URLError {
            return "url_\(urlError.code.rawValue)"
        }
        if let validationError = error as? ModelConnectionValidationError {
            switch validationError {
            case .http(let status): return "http_\(status)"
            case .timeout: return "timeout"
            case .invalidResponse: return "invalid_response"
            case .protocolRejected: return "protocol_rejected"
            case .network(let nested): return errorCategory(nested)
            }
        }
        if error is DoubaoASRProtocolError { return "doubao_protocol" }
        if error is CancellationError { return "cancelled" }
        if error is SpeechPipelineError { return "speech_pipeline" }
        return String(describing: type(of: error))
    }

    static func userFacingMessage(for error: Error) -> String {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == 57 {
            return "ASR 连接已断开，请在设置中验证连接后重试"
        }
        return error.localizedDescription
    }
}

final class RewriteClient {
    private let session: URLSession
    private let diagnosticLog: DiagnosticLog

    init(
        session: URLSession = URLSession(configuration: .ephemeral),
        diagnosticLog: DiagnosticLog = .shared
    ) {
        self.session = session
        self.diagnosticLog = diagnosticLog
    }

    func process(
        configuration: RewriteModelConnectionConfiguration,
        rawText: String,
        preferences: ProductPreferences,
        onUsage: ((LLMTokenUsage?) -> Void)? = nil
    ) async throws -> RewriteResult {
        let requestID = UUID().uuidString
        let startedAt = ContinuousClock.now
        let request = try RewriteRequestBuilder.request(
            baseURL: configuration.baseURL,
            model: configuration.model,
            apiKey: configuration.apiKey,
            rawText: rawText,
            writingMode: preferences.writingMode,
            grammarValidationEnabled: preferences.grammarValidationEnabled,
            dictionaryWords: preferences.dictionaryWords,
            systemPrompt: configuration.systemPrompt
        )
        diagnosticLog.write(
            .info,
            component: "rewrite",
            event: "request.started",
            metadata: [
                "request_id": requestID,
                "model": configuration.model.rawValue,
                "host": request.url?.host ?? "unknown",
                "path": request.url?.path ?? "unknown",
            ]
        )
        var reportedUsage = false
        defer { if !reportedUsage { onUsage?(nil) } }
        do {
            let (data, response) = try await session.data(for: request)
            onUsage?(LLMTokenUsage.parse(data))
            reportedUsage = true
            guard let http = response as? HTTPURLResponse else {
                throw ModelConnectionValidationError.invalidResponse
            }
            guard (200...299).contains(http.statusCode) else {
                throw ModelConnectionValidationError.http(http.statusCode)
            }
            let result = try RewriteRequestBuilder.parseResponse(data, sourceText: rawText)
            diagnosticLog.write(
                .info,
                component: "rewrite",
                event: "request.succeeded",
                metadata: [
                    "request_id": requestID,
                    "http_status": String(http.statusCode),
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                ]
            )
            return result
        } catch {
            let metadata = DiagnosticErrorMetadata.make(
                error: error,
                category: RealtimeASRClient.errorCategory(error),
                safeMessage: "改写请求失败"
            )
            diagnosticLog.write(
                .error,
                component: "rewrite",
                event: "request.failed",
                metadata: metadata.merging([
                    "request_id": requestID,
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                ]) { current, _ in current }
            )
            throw error
        }
    }
}

private extension Duration {
    var milliseconds: Int64 {
        let components = self.components
        return components.seconds * 1_000 + Int64(components.attoseconds / 1_000_000_000_000_000)
    }
}
