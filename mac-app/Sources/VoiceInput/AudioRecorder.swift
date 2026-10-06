import AVFoundation
import Darwin
import VoiceInputCore

final class AudioRecorder {
    private let lifecycle = SerialAudioRecorderLifecycle(onDiagnostic: RecorderDiagnostics.write)

    func start(
        waveformSensitivity: WaveformSensitivity,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void,
        onFailure: ((Error) -> Void)? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        lifecycle.start(
            makeBackend: { EngineAudioRecorderBackend(waveformSensitivity: waveformSensitivity) },
            onLevel: onLevel,
            onPCMData: onPCMData,
            onFailure: onFailure,
            completion: completion
        )
    }

    func stop(completion: (() -> Void)? = nil) {
        lifecycle.stop(completion: completion)
    }
}

private enum RecorderDiagnostics {
    private static let queue = DispatchQueue(label: "com.panghu.voiceinput.capture-diagnostics")

    static func write(_ event: String, _ metadata: [String: String]) {
        // A tap must never wait for log-file I/O. Only counts, formats and timing
        // values reach this queue; no sample bytes or device names are retained.
        queue.async {
            DiagnosticLog.shared.write(.info, component: "recorder", event: event, metadata: metadata)
        }
    }
}

private final class EngineAudioRecorderBackend: AudioRecorderBackend {
    private var engine: AVAudioEngine?
    private var installedTap = false
    private var configurationObserver: NSObjectProtocol?
    private var failureHandler: ((Error) -> Void)?
    private let waveformSensitivity: WaveformSensitivity

    init(waveformSensitivity: WaveformSensitivity) {
        self.waveformSensitivity = waveformSensitivity
    }

    func setFailureHandler(_ handler: @escaping (Error) -> Void) {
        failureHandler = handler
    }

    func start(
        isCurrent: @escaping () -> Bool,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void
    ) throws {
        let capture = CaptureState()
        let engine = AVAudioEngine()
        self.engine = engine
        let input = engine.inputNode
        // The input scope describes hardware. The output scope may still have a
        // default 44.1 kHz stereo format while a Bluetooth input is unavailable.
        let hardwareFormat = input.inputFormat(forBus: 0)
        guard hardwareFormat.sampleRate.isFinite,
              hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }
        guard let converter = RecorderPCMConverter() else {
            throw RecorderError.unsupportedInputFormat
        }
        let waveformSensitivity = waveformSensitivity
        let failureHandler = failureHandler
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak engine] _ in
            guard isCurrent(), let engine else { return }
            // Core Audio posts on an internal queue. Lifecycle enqueues cleanup;
            // never stop or deallocate the engine from this notification itself.
            guard capture.hasStarted, !engine.isRunning, capture.claimFailure() else { return }
            capture.log("capture.configuration_changed", ["engine_running": "false"])
            failureHandler?(AudioRecorderStartupError.configurationChanged)
        }

        guard isCurrent() else { return }
        // Follow each delivered buffer's format after Bluetooth negotiation.
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, when in
            guard isCurrent() else { return }
            let frameLength = Int(buffer.frameLength)
            if capture.claimFirstTap() {
                var metadata = ["frames": String(frameLength),
                                "sample_rate": String(buffer.format.sampleRate),
                                "channels": String(buffer.format.channelCount),
                                "common_format": String(buffer.format.commonFormat.rawValue)]
                if buffer.format.sampleRate > 0 {
                    metadata["buffer_ms"] = String(format: "%.2f", Double(frameLength) / buffer.format.sampleRate * 1_000)
                }
                if when.isHostTimeValid {
                    let elapsed = AVAudioTime.seconds(forHostTime: mach_absolute_time())
                        - AVAudioTime.seconds(forHostTime: when.hostTime)
                    metadata["capture_to_callback_ms"] = String(format: "%.2f", elapsed * 1_000)
                }
                capture.log("capture.first_tap", metadata)
            }
            guard frameLength > 0 else { return }
            if let data = converter.convert(buffer) {
                onLevel(AudioLevelNormalizer.normalize(rms: converter.rms, sensitivity: waveformSensitivity))
                onPCMData(data)
            } else if let reason = converter.failureReason, capture.claimConversionFailure() {
                capture.log("capture.conversion_failed", ["reason": reason.rawValue,
                            "sample_rate": String(buffer.format.sampleRate),
                            "channels": String(buffer.format.channelCount), "frames": String(frameLength)])
                if capture.claimFailure() { failureHandler?(AudioRecorderStartupError.conversionFailed) }
            }
        }
        installedTap = true

        guard isCurrent() else { return }
        engine.prepare()
        capture.log("capture.prepared")
        guard isCurrent() else { return }
        try engine.start()
        capture.markStarted()
        // A route change during start may already have stopped the new engine.
        if !engine.isRunning, capture.claimFailure() {
            failureHandler?(AudioRecorderStartupError.configurationChanged)
        }
    }

    func stop() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        guard let engine else { return }
        if installedTap {
            engine.inputNode.removeTap(onBus: 0)
            installedTap = false
        }
        engine.stop()
        self.engine = nil
    }

    /// Shared only by the tap, the notification callback and the lifecycle queue.
    private final class CaptureState {
        private let lock = NSLock()
        private let startedAt = DispatchTime.now().uptimeNanoseconds
        private var started = false
        private var firstTap = true
        private var conversionFailure = false
        private var failure = false

        var hasStarted: Bool {
            lock.lock()
            defer { lock.unlock() }
            return started
        }

        func markStarted() {
            lock.lock()
            started = true
            lock.unlock()
        }

        func claimFirstTap() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard firstTap else { return false }
            firstTap = false
            return true
        }

        func claimConversionFailure() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !conversionFailure else { return false }
            conversionFailure = true
            return true
        }

        func claimFailure() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            guard !failure else { return false }
            failure = true
            return true
        }

        func log(_ event: String, _ metadata: [String: String] = [:]) {
            var metadata = metadata
            metadata["elapsed_ms"] = String((DispatchTime.now().uptimeNanoseconds - startedAt) / 1_000_000)
            RecorderDiagnostics.write(event, metadata)
        }
    }
}

enum RecorderError: LocalizedError {
    case noInputDevice
    case unsupportedInputFormat

    var errorDescription: String? {
        switch self {
        case .noInputDevice: "麦克风暂未就绪，请稍后重试或检查输入设备"
        case .unsupportedInputFormat: "当前麦克风格式无法转换为语音识别需要的格式"
        }
    }
}
