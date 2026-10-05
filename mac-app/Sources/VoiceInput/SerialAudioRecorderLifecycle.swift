import Foundation

protocol AudioRecorderBackend: AnyObject {
    func start(
        isCurrent: @escaping () -> Bool,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void
    ) throws
    func stop()
}

/// Owns every backend operation on one queue. The lock only orders requests and
/// admits callbacks; it is never held while touching an audio device.
final class SerialAudioRecorderLifecycle {
    private let state = State()

    func start(
        makeBackend: @escaping () -> AudioRecorderBackend,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let state = state
        state.lock.lock()
        state.generation &+= 1
        let generation = state.generation
        state.acceptingPCM = true
        state.queue.async {
            guard state.isCurrent(generation) else { return }
            state.stopBackend()
            guard state.isCurrent(generation) else { return }
            let backend = makeBackend()
            state.backend = backend
            do {
                guard state.isCurrent(generation) else {
                    state.stopBackend()
                    return
                }
                try backend.start(
                    isCurrent: { state.isCurrent(generation) },
                    onLevel: { level in
                        DispatchQueue.main.async {
                            guard state.isAccepting(generation) else { return }
                            onLevel(level)
                        }
                    },
                    onPCMData: { data in
                        state.lock.lock()
                        defer { state.lock.unlock() }
                        guard state.generation == generation, state.acceptingPCM else { return }
                        // Keep this session's callback. An admitted packet precedes
                        // stop on the same queue, even if stop is requested now.
                        state.queue.async {
                            guard state.startedGeneration == generation else { return }
                            onPCMData(data)
                        }
                    }
                )
                guard state.isCurrent(generation) else {
                    state.stopBackend()
                    return
                }
                state.startedGeneration = generation
                DispatchQueue.main.async {
                    guard state.isCurrent(generation) else { return }
                    completion(.success(()))
                }
            } catch {
                state.stopBackend()
                state.lock.lock()
                if state.generation == generation { state.acceptingPCM = false }
                state.lock.unlock()
                DispatchQueue.main.async {
                    guard state.isCurrent(generation) else { return }
                    completion(.failure(error))
                }
            }
        }
        state.lock.unlock()
    }

    /// Completion is a drain barrier for this stop request. Callers that can
    /// replace their own session must also guard its completion with that session.
    func stop(completion: (() -> Void)? = nil) {
        let state = state
        state.lock.lock()
        state.generation &+= 1
        state.acceptingPCM = false
        state.queue.async {
            state.stopBackend()
            if let completion { DispatchQueue.main.async(execute: completion) }
        }
        state.lock.unlock()
    }

    deinit { stop() }

    private final class State {
        let queue = DispatchQueue(label: "com.panghu.voiceinput.audio-recorder", qos: .userInitiated)
        let lock = NSLock()
        var generation: UInt64 = 0 // Protected by lock.
        var acceptingPCM = false // Protected by lock.
        var backend: AudioRecorderBackend? // Accessed only on queue.
        var startedGeneration: UInt64? // Accessed only on queue.

        func isCurrent(_ expected: UInt64) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return generation == expected
        }

        func stopBackend() {
            startedGeneration = nil
            backend?.stop()
            backend = nil
        }

        func isAccepting(_ expected: UInt64) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return generation == expected && acceptingPCM
        }
    }
}
