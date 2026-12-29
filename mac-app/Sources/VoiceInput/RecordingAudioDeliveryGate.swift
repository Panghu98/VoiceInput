import Foundation

/// Receives converted PCM on a non-realtime worker. The target check may run
/// alongside capture, but no audio leaves this gate until it permits delivery.
final class RecordingAudioDeliveryGate: @unchecked Sendable {
    private enum State { case waiting, allowed, closed }
    private let lock = NSLock()
    private var state = State.waiting
    private var buffered: [Data] = []
    private var bufferedBytes = 0
    private var deliveredBytes = 0
    private let maximumBufferedBytes: Int
    // Must only enqueue work, never wait or call back into this gate.
    private let onData: (Data) -> Void
    private let onOverflow: () -> Void

    init(maximumBufferedBytes: Int = 128_000,
         onData: @escaping (Data) -> Void, onOverflow: @escaping () -> Void) {
        self.maximumBufferedBytes = max(0, maximumBufferedBytes)
        self.onData = onData
        self.onOverflow = onOverflow
    }

    var deliveredPCMByteCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return deliveredBytes
    }

    func append(_ data: Data) {
        guard !data.isEmpty else { return }
        lock.lock()
        switch state {
        case .closed:
            lock.unlock()
        case .allowed:
            // Enqueue under the same lock as the initial flush to preserve order.
            deliver(data)
            lock.unlock()
        case .waiting:
            guard data.count <= maximumBufferedBytes - bufferedBytes else {
                state = .closed
                buffered.removeAll()
                bufferedBytes = 0
                lock.unlock()
                onOverflow()
                return
            }
            buffered.append(data)
            bufferedBytes += data.count
            lock.unlock()
        }
    }

    func allowDelivery() {
        lock.lock()
        defer { lock.unlock() }
        guard state == .waiting else { return }
        state = .allowed
        for data in buffered { deliver(data) }
        buffered.removeAll()
        bufferedBytes = 0
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        state = .closed
        buffered.removeAll()
        bufferedBytes = 0
    }

    // Called only while holding lock; saturation marks an unusable duration without dropping audio.
    private func deliver(_ data: Data) {
        onData(data)
        let (total, overflowed) = deliveredBytes.addingReportingOverflow(data.count)
        deliveredBytes = overflowed ? Int.max : total
    }
}
