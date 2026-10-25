import Foundation

protocol AudioRecorderBackend: AnyObject {
    func start(
        isCurrent: @escaping () -> Bool,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void
    ) throws
    func setFailureHandler(_ handler: @escaping (Error) -> Void)
    func stop()
    func stop(reusingResources: Bool)
}

extension AudioRecorderBackend {
    func setFailureHandler(_ handler: @escaping (Error) -> Void) {}
    func stop(reusingResources: Bool) { stop() }
}

enum AudioRecorderStartupError: LocalizedError, Equatable {
    case noPCM
    case configurationChanged
    case conversionFailed
    case bufferOverflow

    var errorDescription: String? {
        switch self {
        case .noPCM: "麦克风未提供音频，请检查输入设备后重试"
        case .configurationChanged: "麦克风音频配置已变化，请重试"
        case .conversionFailed: "麦克风音频转换失败，请检查输入设备后重试"
        case .bufferOverflow: "录音处理未能跟上输入，请重试"
        }
    }

    var diagnosticReason: String {
        switch self {
        case .noPCM: "no_pcm"
        case .configurationChanged: "configuration_changed"
        case .conversionFailed: "conversion_failed"
        case .bufferOverflow: "buffer_overflow"
        }
    }
}

/// Owns every backend operation on one queue. The lock only orders requests and
/// admits callbacks; it is never held while touching an audio device.
final class SerialAudioRecorderLifecycle {
    private let state: State

    init(firstPCMTimeout: TimeInterval = 2,
         onDiagnostic: @escaping (String, [String: String]) -> Void = { _, _ in }) {
        state = State(firstPCMTimeout: firstPCMTimeout, onDiagnostic: onDiagnostic)
    }

    func start(
        makeBackend: @escaping () -> AudioRecorderBackend,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void,
        onFailure: ((Error) -> Void)? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let state = state
        state.lock.lock()
        state.generation &+= 1
        let session = Session(generation: state.generation, makeBackend: makeBackend,
                              onLevel: onLevel, onPCMData: onPCMData,
                              onFailure: onFailure, completion: completion)
        state.acceptingPCM = true
        state.drainingGeneration = nil
        state.queue.async {
            guard state.isCurrent(session.generation) else { return }
            state.stopBackend()
            guard state.isCurrent(session.generation) else { return }
            state.session = session
            state.startAttempt(session)
        }
        state.lock.unlock()
    }

    /// Completion is a drain barrier for this stop request. Callers that can
    /// replace their own session must also guard its completion with that session.
    func stop(completion: (() -> Void)? = nil) {
        let state = state
        state.lock.lock()
        let drainingGeneration = state.generation
        state.drainingGeneration = state.acceptingPCM ? drainingGeneration : nil
        state.generation &+= 1
        state.acceptingPCM = false
        let stopGeneration = state.generation
        state.queue.async {
            let stoppingSession = state.session
            stoppingSession?.stopGeneration = stopGeneration
            let canReuse = stoppingSession?.generation == drainingGeneration
                && stoppingSession?.ready == true && stoppingSession?.attempt == 1
            state.stopBackend(preservingAttempt: true, reusingResources: canReuse)
            state.lock.lock()
            if state.drainingGeneration == drainingGeneration { state.drainingGeneration = nil }
            state.lock.unlock()
            // stop() synchronously drains backend-owned buffers. Their admitted
            // callbacks were queued while stopping and must run before completion.
            state.queue.async {
                if state.session === stoppingSession { state.session = nil }
                if let completion { DispatchQueue.main.async(execute: completion) }
            }
        }
        state.lock.unlock()
    }

    deinit { stop() }

    private final class Session {
        let generation: UInt64
        let makeBackend: () -> AudioRecorderBackend
        let onLevel: (Double) -> Void
        let onPCMData: (Data) -> Void
        let onFailure: ((Error) -> Void)?
        let completion: (Result<Void, Error>) -> Void
        let requestedAt = DispatchTime.now().uptimeNanoseconds
        var attempt: UInt64 = 0
        var startedAttempt: UInt64?
        var stopGeneration: UInt64?
        var ready = false
        var firstLevel: Double?
        var timeout: DispatchWorkItem?

        init(generation: UInt64, makeBackend: @escaping () -> AudioRecorderBackend,
             onLevel: @escaping (Double) -> Void, onPCMData: @escaping (Data) -> Void,
             onFailure: ((Error) -> Void)?, completion: @escaping (Result<Void, Error>) -> Void) {
            self.generation = generation
            self.makeBackend = makeBackend
            self.onLevel = onLevel
            self.onPCMData = onPCMData
            self.onFailure = onFailure
            self.completion = completion
        }
    }

    private final class State {
        let queue = DispatchQueue(label: "com.panghu.voiceinput.audio-recorder", qos: .userInitiated)
        let lock = NSLock()
        let firstPCMTimeout: TimeInterval
        let onDiagnostic: (String, [String: String]) -> Void
        var generation: UInt64 = 0 // Protected by lock.
        var acceptingPCM = false // Protected by lock.
        var drainingGeneration: UInt64? // Protected by lock; only PCM, never UI callbacks.
        var activeAttempt: UInt64 = 0 // Protected by lock.
        var backend: AudioRecorderBackend? // Accessed only on queue.
        var session: Session? // Accessed only on queue.

        init(firstPCMTimeout: TimeInterval, onDiagnostic: @escaping (String, [String: String]) -> Void) {
            self.firstPCMTimeout = max(0.01, firstPCMTimeout)
            self.onDiagnostic = onDiagnostic
        }

        func startAttempt(_ session: Session) {
            guard isCurrent(session.generation) else { return }
            session.attempt &+= 1
            let attempt = session.attempt
            session.firstLevel = nil
            lock.lock()
            activeAttempt = attempt
            lock.unlock()
            let backend = session.makeBackend()
            self.backend = backend
            backend.setFailureHandler { [weak self, weak session] error in
                guard let self, let session else { return }
                self.admitPCM(session, attempt: attempt) {
                    self.fail(session, attempt: attempt, error: error)
                }
            }
            do {
                try backend.start(
                    isCurrent: { [weak self] in self?.isAccepting(session.generation, attempt: attempt) == true },
                    onLevel: { [weak self, weak session] level in
                        guard let self, let session else { return }
                        self.admit(session, attempt: attempt) {
                            guard self.session === session, session.startedAttempt == attempt else { return }
                            if !session.ready {
                                session.firstLevel = level
                            } else {
                                DispatchQueue.main.async {
                                    guard self.isAccepting(session.generation, attempt: attempt) else { return }
                                    session.onLevel(level)
                                }
                            }
                        }
                    },
                    onPCMData: { [weak self, weak session] data in
                        guard !data.isEmpty, let self, let session else { return }
                        self.admitPCM(session, attempt: attempt) {
                            // Admitted packets stay ahead of stop on this queue.
                            guard self.session === session, session.startedAttempt == attempt else { return }
                            if !session.ready {
                                session.ready = true
                                session.timeout?.cancel()
                                session.timeout = nil
                                self.diagnose("capture.first_pcm", session: session,
                                              metadata: ["bytes": String(data.count)])
                                let firstLevel = session.firstLevel
                                DispatchQueue.main.async {
                                    guard self.isCurrent(session.generation) else { return }
                                    session.completion(.success(()))
                                    // The owner enters .recording before its first level.
                                    if let firstLevel, self.isAccepting(session.generation, attempt: attempt) {
                                        session.onLevel(firstLevel)
                                    }
                                }
                            }
                            session.onPCMData(data)
                        }
                    }
                )
                guard isAccepting(session.generation, attempt: attempt) else {
                    stopBackend()
                    return
                }
                session.startedAttempt = attempt
                diagnose("capture.engine_started", session: session)
                let timeout = DispatchWorkItem { [weak self, weak session] in
                    guard let self, let session, !session.ready else { return }
                    self.fail(session, attempt: attempt, error: AudioRecorderStartupError.noPCM)
                }
                session.timeout = timeout
                queue.asyncAfter(deadline: .now() + firstPCMTimeout, execute: timeout)
            } catch {
                fail(session, attempt: attempt, error: error)
            }
        }

        func fail(_ session: Session, attempt: UInt64, error: Error) {
            guard self.session === session, session.attempt == attempt else { return }
            let wasReady = session.ready
            if !isAccepting(session.generation, attempt: attempt) {
                // A failure discovered while draining belongs to the same stop
                // request. Deliver it before completion so callers cannot finish
                // truncated audio as success. A cancel/replacement revokes it.
                guard wasReady,
                      let stoppedAt = session.stopGeneration ?? drainingStopGeneration(session.generation),
                      isCurrent(stoppedAt) else { return }
                diagnose("capture.failed", session: session,
                         metadata: ["reason": (error as? AudioRecorderStartupError)?.diagnosticReason ?? "backend_failed",
                                    "during_stop": "true"])
                stopBackend()
                self.session = nil
                DispatchQueue.main.async {
                    guard self.isCurrent(stoppedAt) else { return }
                    session.onFailure?(error)
                }
                return
            }
            let canRetry = !wasReady && attempt == 1 && error is AudioRecorderStartupError
            diagnose(canRetry ? "capture.retry" : "capture.failed", session: session,
                     metadata: ["reason": (error as? AudioRecorderStartupError)?.diagnosticReason ?? "backend_failed"])
            stopBackend()
            if canRetry {
                startAttempt(session)
                return
            }
            lock.lock()
            if generation == session.generation { acceptingPCM = false }
            lock.unlock()
            self.session = nil
            DispatchQueue.main.async {
                guard self.isCurrent(session.generation) else { return }
                if wasReady { session.onFailure?(error) }
                else { session.completion(.failure(error)) }
            }
        }

        /// Ordering admission and enqueue with stop preserves its drain barrier.
        func admit(_ session: Session, attempt: UInt64, _ operation: @escaping () -> Void) {
            lock.lock()
            defer { lock.unlock() }
            guard generation == session.generation, acceptingPCM, activeAttempt == attempt else { return }
            queue.async(execute: operation)
        }

        /// stop rejects new UI events immediately but allows the backend to
        /// deliver already captured tail frames before its synchronous barrier.
        /// A new start revokes this allowance, isolating replaced sessions.
        func admitPCM(_ session: Session, attempt: UInt64, _ operation: @escaping () -> Void) {
            lock.lock()
            defer { lock.unlock() }
            let current = generation == session.generation && acceptingPCM
            let draining = drainingGeneration == session.generation
            guard (current || draining), activeAttempt == attempt else { return }
            queue.async(execute: operation)
        }

        func drainingStopGeneration(_ expected: UInt64) -> UInt64? {
            lock.lock()
            defer { lock.unlock() }
            return drainingGeneration == expected ? generation : nil
        }

        func isCurrent(_ expected: UInt64) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return generation == expected
        }

        func isAccepting(_ expected: UInt64, attempt: UInt64) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return generation == expected && acceptingPCM && activeAttempt == attempt
        }

        func stopBackend(preservingAttempt: Bool = false, reusingResources: Bool = false) {
            session?.timeout?.cancel()
            session?.timeout = nil
            if !preservingAttempt { session?.startedAttempt = nil }
            backend?.stop(reusingResources: reusingResources)
            backend = nil
        }

        func diagnose(_ event: String, session: Session, metadata: [String: String] = [:]) {
            var metadata = metadata
            metadata["generation"] = String(session.generation)
            metadata["attempt"] = String(session.attempt)
            metadata["elapsed_ms"] = String((DispatchTime.now().uptimeNanoseconds - session.requestedAt) / 1_000_000)
            onDiagnostic(event, metadata)
        }
    }
}
