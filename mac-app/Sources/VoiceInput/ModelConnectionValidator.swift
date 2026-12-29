import Foundation
import VoiceInputCore

enum ModelConnectionValidationState: Equatable {
    case idle
    case validating
    case succeeded
    case failed(String)

    var isValidating: Bool { self == .validating }
}

protocol ModelConnectionValidating {
    func validate(stage: ModelStage, baseURL: String, modelID: String, apiKey: String,
                  asrProtocol: ASRProtocolKind?,
                  onUsage: ((LLMTokenUsage?) -> Void)?) async throws
}

final class ModelConnectionValidator: ModelConnectionValidating {
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 15
            configuration.timeoutIntervalForResource = 15
            configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            self.session = URLSession(configuration: configuration)
        }
    }

    func validate(stage: ModelStage, baseURL: String, modelID: String, apiKey: String,
                  asrProtocol: ASRProtocolKind? = nil,
                  onUsage: ((LLMTokenUsage?) -> Void)? = nil) async throws {
        switch stage {
        case .asr:
            let model: ASRModel
            if let asrProtocol { model = ASRModel(modelID: modelID, protocolKind: asrProtocol) }
            else if let legacy = ASRModel(rawValue: modelID) { model = legacy }
            else { throw LocalModelConfigurationError.missingASRProtocol }
            let request = try ModelValidationRequestBuilder.asrRequest(
                baseURL: baseURL,
                model: model,
                apiKey: apiKey
            )
            try await WebSocketSessionProbe().connect(using: request, protocolKind: model.protocolKind)
        case .rewrite:
            guard let model = RewriteModel(rawValue: modelID) else {
                throw ModelConnectionValidationError.invalidResponse
            }
            let request = try ModelValidationRequestBuilder.rewriteRequest(
                baseURL: baseURL,
                model: model,
                apiKey: apiKey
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
                guard ModelValidationRequestBuilder.isValidRewriteResponse(data) else {
                    throw ModelConnectionValidationError.invalidResponse
                }
            } catch let error as ModelConnectionValidationError {
                throw error
            } catch {
                throw ModelConnectionValidationError.network(error)
            }
        }
    }
}

private final class WebSocketSessionProbe: NSObject, URLSessionWebSocketDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Void, Error>?
    private var task: URLSessionWebSocketTask?
    private var session: URLSession?
    private var timeoutWorkItem: DispatchWorkItem?
    private var protocolKind: ASRProtocolKind = .qwenRealtime

    func connect(using request: URLRequest, protocolKind: ASRProtocolKind) async throws {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                self.continuation = continuation
                self.protocolKind = protocolKind
                let configuration = URLSessionConfiguration.ephemeral
                configuration.timeoutIntervalForRequest = 10
                configuration.timeoutIntervalForResource = 10
                let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
                let task = session.webSocketTask(with: request)
                self.session = session
                self.task = task
                let timeout = DispatchWorkItem { [weak self] in
                    self?.finish(.failure(ModelConnectionValidationError.timeout))
                }
                timeoutWorkItem = timeout
                lock.unlock()

                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 10, execute: timeout)
                task.resume()
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    func urlSession(
        _ session: URLSession,
        webSocketTask: URLSessionWebSocketTask,
        didOpenWithProtocol protocol: String?
    ) {
        do {
            let message: URLSessionWebSocketTask.Message
            switch protocolKind {
            case .qwenRealtime:
                message = .string(try QwenRealtimeASRMessageBuilder.sessionUpdate())
            case .doubaoBigModel:
                message = .data(try DoubaoASRFrameBuilder.initialRequest())
            }
            webSocketTask.send(message) { [weak self] error in
                if let error {
                    self?.finish(.failure(ModelConnectionValidationError.network(error)))
                } else {
                    self?.receiveNext()
                }
            }
        } catch {
            finish(.failure(error))
        }
    }

    private func receiveNext() {
        lock.lock()
        guard continuation != nil, let task else {
            lock.unlock()
            return
        }
        lock.unlock()

        task.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                let data: Data
                switch message {
                case .data(let value): data = value
                case .string(let value): data = Data(value.utf8)
                @unknown default:
                    self.finish(.failure(ModelConnectionValidationError.invalidResponse))
                    return
                }
                do {
                    switch self.protocolKind {
                    case .qwenRealtime:
                        let event = try ASRServerEventParser.parse(data)
                        switch ASRSessionValidationGate.decision(for: event) {
                        case .waiting:
                            self.receiveNext()
                        case .succeeded:
                            self.finish(.success(()))
                        case .failed:
                            self.finish(.failure(ModelConnectionValidationError.protocolRejected))
                        }
                    case .doubaoBigModel:
                        switch try DoubaoASRFrameParser.parse(data) {
                        case .failed:
                            self.finish(.failure(ModelConnectionValidationError.protocolRejected))
                        case .ready, .partial, .completed:
                            self.finish(.success(()))
                        }
                    }
                } catch {
                    self.finish(.failure(ModelConnectionValidationError.invalidResponse))
                }
            case .failure(let error):
                self.finish(.failure(ModelConnectionValidationError.network(error)))
            }
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let response = task.response as? HTTPURLResponse,
           !(200...399).contains(response.statusCode) {
            finish(.failure(ModelConnectionValidationError.http(response.statusCode)))
        } else if let error {
            finish(.failure(ModelConnectionValidationError.network(error)))
        } else {
            finish(.failure(ModelConnectionValidationError.invalidResponse))
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        guard let continuation else {
            lock.unlock()
            return
        }
        self.continuation = nil
        let task = self.task
        let session = self.session
        self.task = nil
        self.session = nil
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        lock.unlock()

        task?.cancel(with: .normalClosure, reason: nil)
        session?.invalidateAndCancel()
        continuation.resume(with: result)
    }
}

enum ModelConnectionValidationError: LocalizedError {
    case http(Int)
    case timeout
    case invalidResponse
    case protocolRejected
    case network(Error)

    var errorDescription: String? {
        switch self {
        case .http(let status): ModelValidationRequestBuilder.errorMessage(forHTTPStatus: status)
        case .timeout: "连接超时，请检查网络和 Base URL 后重试"
        case .invalidResponse: "服务返回了无法识别的响应"
        case .protocolRejected: "ASR 会话配置被服务拒绝，请检查模型、地址和协议参数"
        case .network(let error):
            if let urlError = error as? URLError {
                switch urlError.code {
                case .notConnectedToInternet: "当前网络不可用"
                case .cannotFindHost, .dnsLookupFailed: "无法找到服务地址，请检查 Base URL"
                case .cannotConnectToHost: "无法连接模型服务，请检查地址和网络"
                case .secureConnectionFailed, .serverCertificateUntrusted: "TLS 安全连接失败"
                case .timedOut: "连接超时，请稍后重试"
                case .cancelled: "验证已取消"
                default: "网络连接失败（\(urlError.code.rawValue)）"
                }
            } else {
                "网络连接失败"
            }
        }
    }
}
