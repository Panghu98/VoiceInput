import AVFoundation
import Darwin
import VoiceInputCore

final class AudioRecorder: MicrophoneDetecting {
    private let engineCache = RecorderEngineCache()
    private let lifecycle = SerialAudioRecorderLifecycle(onDiagnostic: RecorderDiagnostics.write)

    func start(
        selectedDeviceUID: String? = nil,
        waveformSensitivity: WaveformSensitivity,
        rawLevels: Bool = false,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void,
        onFailure: ((Error) -> Void)? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        let engineCache = engineCache
        lifecycle.start(
            makeBackend: {
                EngineAudioRecorderBackend(selectedDeviceUID: selectedDeviceUID,
                    waveformSensitivity: waveformSensitivity, rawLevels: rawLevels, engineCache: engineCache)
            },
            onLevel: onLevel,
            onPCMData: onPCMData,
            onFailure: onFailure,
            completion: completion
        )
    }

    func stop(caller: StaticString = #function, completion: (() -> Void)? = nil) {
        RecorderDiagnostics.write("capture.stop_requested", ["caller": String(describing: caller)])
        lifecycle.stop(completion: completion)
    }

    func startDetection(selectedUID: String?, onRMS: @escaping (Double) -> Void,
                        onFailure: @escaping (Error) -> Void,
                        completion: @escaping (Result<Void, Error>) -> Void) {
        start(selectedDeviceUID: selectedUID, waveformSensitivity: .standard, rawLevels: true,
              onLevel: onRMS, onPCMData: { _ in }, onFailure: onFailure, completion: completion)
    }

    func stopDetection() { stop() }
}

private enum RecorderDiagnostics {
    private static let queue = DispatchQueue(label: "com.panghu.voiceinput.capture-diagnostics")

    static func write(_ event: String, _ metadata: [String: String]) {
        // Capture processing must never wait for log-file I/O. Only counts, formats and timing
        // values reach this queue; no sample bytes or device names are retained.
        queue.async {
            DiagnosticLog.shared.write(.info, component: "recorder", event: event, metadata: metadata)
        }
    }
}

private final class EngineAudioRecorderBackend: AudioRecorderBackend {
    private var engine: AVAudioEngine?
    private var sink: AVAudioSinkNode?
    private var bridge: RecorderSinkBridge?
    private var configurationObserver: NSObjectProtocol?
    private var failureHandler: ((Error) -> Void)?
    private var resource: RecorderEngineResource?
    private var capture: RecorderCaptureState?
    private let engineCache: RecorderEngineCache
    private let waveformSensitivity: WaveformSensitivity
    private let selectedDeviceUID: String?
    private let rawLevels: Bool

    init(selectedDeviceUID: String?, waveformSensitivity: WaveformSensitivity, rawLevels: Bool,
         engineCache: RecorderEngineCache) {
        self.selectedDeviceUID = selectedDeviceUID
        self.waveformSensitivity = waveformSensitivity
        self.rawLevels = rawLevels
        self.engineCache = engineCache
    }

    func setFailureHandler(_ handler: @escaping (Error) -> Void) {
        failureHandler = handler
    }

    func start(
        isCurrent: @escaping () -> Bool,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void
    ) throws {
        let device = try MicrophoneDevices.resolve(selectedDeviceUID)
        let capture = RecorderCaptureState(onDiagnostic: RecorderDiagnostics.write)
        self.capture = capture
        let reused = engineCache.take(for: device)
        let engine = reused?.engine ?? AVAudioEngine()
        if reused == nil { capture.log("capture.engine_created") }
        capture.log("capture.engine_acquired", ["engine_reused": String(reused != nil)])
        self.engine = engine
        self.resource = reused
        let waveformSensitivity = waveformSensitivity
        let rawLevels = rawLevels
        let failureHandler = failureHandler
        let input = engine.inputNode
        guard let unit = input.audioUnit else { throw MicrophoneDeviceError.routingFailed }
        try MicrophoneDevices.select(device, on: unit)
        capture.log("capture.io_selected", Self.ioMetadata(unit))
        // Bind the device before observing external route changes or reading its format.
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak engine] _ in
            guard isCurrent(), let engine else { return }
            // Core Audio posts on an internal queue. Lifecycle enqueues cleanup;
            // never stop or deallocate the engine from this notification itself.
            let wasStarted = capture.recordConfigurationChange()
            guard wasStarted, !engine.isRunning, capture.claimFailure() else { return }
            capture.log("capture.configuration_changed", ["engine_running": "false"])
            failureHandler?(AudioRecorderStartupError.configurationChanged)
        }

        capture.log("capture.input_resolved")
        // The input scope describes hardware. The output scope may still have a
        // default 44.1 kHz stereo format while a Bluetooth input is unavailable.
        let hardwareFormat = input.inputFormat(forBus: 0)
        capture.log("capture.format_read")
        guard hardwareFormat.sampleRate.isFinite,
              hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }
        let resource = reused ?? RecorderEngineResource(engine: engine, device: device, format: hardwareFormat)
        self.resource = resource
        try capture.checkConfiguration()
        try resource.checkConfiguration()

        guard isCurrent() else { return }
        guard let bridge = RecorderSinkBridge(
            format: hardwareFormat,
            onFirstPacket: { packet in
                var metadata = ["frames": String(packet.frames),
                                "sample_rate": String(hardwareFormat.sampleRate),
                                "channels": String(hardwareFormat.channelCount),
                                "common_format": String(hardwareFormat.commonFormat.rawValue),
                                "buffer_ms": String(format: "%.2f", Double(packet.frames) / hardwareFormat.sampleRate * 1_000)]
                let workerDelay = AVAudioTime.seconds(forHostTime: mach_absolute_time())
                    - AVAudioTime.seconds(forHostTime: packet.callbackHostTime)
                metadata["callback_to_worker_ms"] = String(format: "%.2f", workerDelay * 1_000)
                if packet.hostTime > 0 {
                    let elapsed = AVAudioTime.seconds(forHostTime: packet.callbackHostTime)
                        - AVAudioTime.seconds(forHostTime: packet.hostTime)
                    metadata["capture_to_callback_ms"] = String(format: "%.2f", elapsed * 1_000)
                }
                capture.log("capture.first_hardware_buffer", metadata)
            },
            onDiagnostic: { event, metadata in capture.log(event, metadata) },
            onPCM: { data, rms in
                capture.recordSignal(rms: rms)
                // Lifecycle admits these callbacks, including accepted tail frames
                // during stop. Never call isCurrent from the realtime receiver.
                onLevel(rawLevels ? Double(rms) : AudioLevelNormalizer.normalize(rms: rms, sensitivity: waveformSensitivity))
                onPCMData(data)
            },
            onFailure: { reason in
                capture.log("capture.sink_failed", ["reason": reason])
                if capture.claimFailure() {
                    let error: AudioRecorderStartupError
                    switch reason {
                    case "buffer_format_changed": error = .configurationChanged
                    case "ring_overflow": error = .bufferOverflow
                    default: error = .conversionFailed
                    }
                    failureHandler?(error)
                }
            }
        ) else { throw RecorderError.unsupportedInputFormat }
        self.bridge = bridge
        capture.log("capture.bridge_prepared")
        let sink = AVAudioSinkNode { [bridge] timestamp, frames, buffers in
            bridge.receive(timestamp, frames: frames, buffers: buffers)
        }
        self.sink = sink
        engine.attach(sink)
        // The sink has no format converter: use the actual input hardware
        // format. A route change stops this attempt and rebuilds its graph.
        try capture.checkConfiguration()
        engine.connect(input, to: sink, format: hardwareFormat)
        capture.log("capture.graph_connected")
        bridge.startDraining()

        guard isCurrent() else { return }
        try capture.checkConfiguration()
        engine.prepare()
        capture.log("capture.prepared")
        guard isCurrent() else { return }
        try capture.checkConfiguration()
        try resource.checkConfiguration()
        try engine.start()
        try capture.markStarted()
        try resource.checkConfiguration()
        capture.log("capture.io_started", Self.ioMetadata(unit))
        // A route change during start may already have stopped the new engine.
        if !engine.isRunning, capture.claimFailure() {
            failureHandler?(AudioRecorderStartupError.configurationChanged)
        }
    }

    func stop() { stop(reusingResources: false) }

    func stop(reusingResources: Bool) {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        bridge?.closeInput()
        engine?.stop()
        if let engine, let sink { engine.detach(sink) }
        // stopAndDrain waits for the final realtime copy and all conversion
        // callbacks. Keep both sink and bridge alive through this barrier.
        bridge?.stopAndDrain()
        var cached = false
        if reusingResources, capture?.canReuseStoppedEngine == true, let resource {
            cached = engineCache.store(resource)
        }
        if !cached { engineCache.discard() }
        if let engine {
            RecorderDiagnostics.write("capture.stopped", ["engine_running": String(engine.isRunning),
                                                           "engine_cached": String(cached)])
        }
        sink = nil
        bridge = nil
        resource = nil
        capture = nil
        engine = nil
    }

    /// Query only the existing input unit; accessing outputNode would create it.
    /// Unsupported properties stay diagnostic failures and cannot fail capture.
    private static func ioMetadata(_ unit: AudioUnit) -> [String: String] {
        var values: [String: String] = [:]
        // SDK imports this as nonoptional, but its documented result may be NULL.
        let component: AudioComponent? = AudioComponentInstanceGetComponent(unit)
        if let component {
            var description = AudioComponentDescription()
            let status = AudioComponentGetDescription(component, &description)
            values["component_status"] = String(status)
            if status == noErr { values["component_subtype"] = String(description.componentSubType) }
        } else {
            values["component_status"] = String(kAudio_ParamError)
        }
        for (name, scope, element) in [("input", kAudioUnitScope_Input, AudioUnitElement(1)),
                                        ("output", kAudioUnitScope_Output, AudioUnitElement(0))] {
            var enabled: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            let status = AudioUnitGetProperty(unit, kAudioOutputUnitProperty_EnableIO, scope, element, &enabled, &size)
            values[name + "_enable_status"] = String(status)
            if status == noErr, size == MemoryLayout<UInt32>.size {
                values[name + "_enabled"] = String(enabled)
            }
        }
        return values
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
