import Foundation

/// Only used by setup, the conversion worker and configuration notifications;
/// never accessed from the realtime sink block.
final class RecorderCaptureState {
    private let lock = NSLock()
    private let startedAt = DispatchTime.now().uptimeNanoseconds
    private let onDiagnostic: (String, [String: String]) -> Void
    private var hasSignal = false
    private var started = false
    private var configurationChanged = false
    private var failure = false

    init(onDiagnostic: @escaping (String, [String: String]) -> Void = { _, _ in }) {
        self.onDiagnostic = onDiagnostic
    }

    /// Called only on the conversion worker. No signal value or sample content
    /// enters diagnostics; -60 dBFS is solely a fixed presence threshold.
    /// This marks the current backend attempt, not speech onset.
    func recordSignal(rms: Float) {
        guard rms.isFinite, rms > 0.001 else { return }
        lock.lock()
        guard !hasSignal else { lock.unlock(); return }
        hasSignal = true
        lock.unlock()
        log("capture.first_signal")
    }

    /// A notification can precede engine.start returning. Remember it so setup
    /// does not keep an obsolete format just because running was still false.
    @discardableResult func recordConfigurationChange() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        configurationChanged = true
        return started
    }

    func checkConfiguration() throws {
        lock.lock()
        let changed = configurationChanged
        lock.unlock()
        if changed { throw AudioRecorderStartupError.configurationChanged }
    }

    func markStarted() throws {
        lock.lock()
        started = true
        let changed = configurationChanged
        lock.unlock()
        if changed { throw AudioRecorderStartupError.configurationChanged }
    }

    func claimFailure() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !failure else { return false }
        failure = true
        return true
    }

    /// Read after stopAndDrain: the worker may discover an error in its final buffers.
    var canReuseStoppedEngine: Bool {
        lock.lock()
        defer { lock.unlock() }
        return started && !configurationChanged && !failure
    }

    func log(_ event: String, _ values: [String: String] = [:]) {
        var metadata = values
        metadata["elapsed_ms"] = String((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
        onDiagnostic(event, metadata)
    }
}
