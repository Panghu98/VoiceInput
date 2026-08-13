import Foundation
import VoiceInputCore

final class RealtimeASRClient: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
    var onTranscript: ((String) -> Void)?
    var onFailure: ((String) -> Void)?

    private let stateQueue = DispatchQueue(label: "com.panghu.voiceinput.asr-session")
    private let diagnosticLog: DiagnosticLog
    private let diagnosticSessionID = UUID().uuidString
    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var pendingMessages: [URLSessionWebSocketTask.Message] = []
    private var sendGate = QwenRealtimeASRSendGate()
    private var isSending = false
    private var finalTranscript = ""
    private var partialTranscript = ""
    private var finishContinuation: CheckedContinuation<String, Error>?
    private var timeoutWorkItem: DispatchWorkItem?
    private var isClosed = false
    private var terminalError: Error?
    private var audioChunkCount = 0
    private var audioByteCount = 0
    private var startedAt = ContinuousClock.now

    init(diagnosticLog: DiagnosticLog = .shared) {
        self.diagnosticLog = diagnosticLog
        super.init()
    }

    func start(configuration: ASRModelConnectionConfiguration) throws {
        let request = try ModelValidationRequestBuilder.asrRequest(
            baseURL: configuration.baseURL,
            modelID: configuration.model.rawValue,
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
            sendGate = QwenRealtimeASRSendGate()
            finalTranscript = ""
            partialTranscript = ""
            pendingMessages.removeAll()
            audioChunkCount = 0
            audioByteCount = 0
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
        enqueue(text: try QwenRealtimeASRMessageBuilder.sessionUpdate())
    }

    func append(_ pcmData: Data) {
        guard !pcmData.isEmpty else { return }
        stateQueue.async { [weak self] in
            guard let self, !self.isClosed else { return }
            self.audioChunkCount += 1
            self.audioByteCount += pcmData.count
            self.enqueueActionsLocked(self.sendGate.append(pcmData))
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
                    self.enqueueActionsLocked(self.sendGate.requestFinish())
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
        do {
            let event = try ASRServerEventParser.parse(data)
            stateQueue.async { [weak self] in
                guard let self, !self.isClosed else { return }
                switch event {
                case .sessionCreated:
                    self.log(.info, "session.created")
                case .sessionUpdated:
                    let bufferedChunkCount = self.sendGate.bufferedChunkCount
                    self.log(
                        .info,
                        "session.updated",
                        metadata: ["buffered_chunks": String(bufferedChunkCount)]
                    )
                    self.enqueueActionsLocked(self.sendGate.markSessionUpdated())
                case .partial(let text):
                    self.partialTranscript = text
                    self.log(.debug, "transcript.partial", metadata: ["characters": String(text.count)])
                    let preparedText = LeadingSpeechFillerSanitizer.sanitize(text)
                    DispatchQueue.main.async { [weak self] in self?.onTranscript?(preparedText) }
                case .completed(let text):
                    self.finalTranscript = text
                    self.partialTranscript = text
                    self.log(.info, "transcript.completed", metadata: ["characters": String(text.count)])
                    let preparedText = LeadingSpeechFillerSanitizer.sanitize(text)
                    DispatchQueue.main.async { [weak self] in self?.onTranscript?(preparedText) }
                case .finished:
                    self.log(.info, "session.finished")
                    let transcript = self.finalTranscript.isEmpty ? self.partialTranscript : self.finalTranscript
                    if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        self.finishLocked(.failure(SpeechPipelineError.emptyASRResult))
                    } else {
                        self.finishLocked(.success(transcript))
                    }
                case .failed(let message):
                    self.log(.error, "session.failed", metadata: ["error_category": "server_error"])
                    self.finishLocked(.failure(SpeechPipelineError.invalidInput(message)))
                case .ignored:
                    self.log(.debug, "event.ignored", metadata: ["event_type": Self.eventType(from: data)])
                    break
                }
            }
        } catch {
            stateQueue.async { [weak self] in
                self?.log(.error, "event.parse_failed", metadata: ["error_category": Self.errorCategory(error)])
                self?.finishLocked(.failure(error))
            }
        }
    }

    private func enqueue(text: String) {
        stateQueue.async { [weak self] in self?.enqueueLocked(text: text) }
    }

    private func enqueueLocked(text: String) {
        guard !isClosed else { return }
        pendingMessages.append(.string(text))
        sendNextLocked()
    }

    private func enqueueActionsLocked(_ actions: [QwenRealtimeASRSendAction]) {
        do {
            for action in actions {
                switch action {
                case .audio(let data):
                    enqueueLocked(text: try QwenRealtimeASRMessageBuilder.audioAppend(data))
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
                        ]
                    )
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
        task.send(message) { [weak self] error in
            self?.stateQueue.async { [weak self] in
                guard let self else { return }
                self.isSending = false
                if let error { self.finishLocked(.failure(error)) }
                else { self.sendNextLocked() }
            }
        }
    }

    private func finishLocked(_ result: Result<String, Error>) {
        guard !isClosed else { return }
        isClosed = true
        let shouldNotifyFailure: Bool
        if case .failure(let error) = result {
            terminalError = error
            shouldNotifyFailure = finishContinuation == nil && !(error is CancellationError)
            log(
                .error,
                "session.terminated",
                metadata: [
                    "error_category": Self.errorCategory(error),
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                ]
            )
        } else {
            shouldNotifyFailure = false
            log(
                .info,
                "session.succeeded",
                metadata: ["duration_ms": String(startedAt.duration(to: .now).milliseconds)]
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
        stateQueue.async { [weak self] in self?.log(.info, "websocket.opened") }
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
        preferences: ProductPreferences
    ) async throws -> RewriteResult {
        let requestID = UUID().uuidString
        let startedAt = ContinuousClock.now
        let request = try RewriteRequestBuilder.request(
            baseURL: configuration.baseURL,
            modelID: configuration.model.rawValue,
            apiKey: configuration.apiKey,
            rawText: rawText,
            writingMode: preferences.writingMode,
            grammarValidationEnabled: preferences.grammarValidationEnabled,
            dictionaryWords: preferences.dictionaryWords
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
        do {
            let (data, response) = try await session.data(for: request)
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
            diagnosticLog.write(
                .error,
                component: "rewrite",
                event: "request.failed",
                metadata: [
                    "request_id": requestID,
                    "error_category": RealtimeASRClient.errorCategory(error),
                    "duration_ms": String(startedAt.duration(to: .now).milliseconds),
                ]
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
