import AVFoundation
import VoiceInputCore

final class AudioRecorder {
    private let lifecycle = SerialAudioRecorderLifecycle()

    func start(
        waveformSensitivity: WaveformSensitivity,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        lifecycle.start(
            makeBackend: { EngineAudioRecorderBackend(waveformSensitivity: waveformSensitivity) },
            onLevel: onLevel,
            onPCMData: onPCMData,
            completion: completion
        )
    }

    func stop(completion: (() -> Void)? = nil) {
        lifecycle.stop(completion: completion)
    }
}

private final class EngineAudioRecorderBackend: AudioRecorderBackend {
    private var engine: AVAudioEngine?
    private var installedTap = false
    private let waveformSensitivity: WaveformSensitivity

    init(waveformSensitivity: WaveformSensitivity) {
        self.waveformSensitivity = waveformSensitivity
    }

    func start(
        isCurrent: @escaping () -> Bool,
        onLevel: @escaping (Double) -> Void,
        onPCMData: @escaping (Data) -> Void
    ) throws {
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

        guard isCurrent() else { return }
        // Do not apply a format sampled before the device finishes negotiating.
        input.installTap(onBus: 0, bufferSize: 1024, format: nil) { buffer, _ in
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0 else { return }
            if let channel = buffer.floatChannelData?.pointee {
                var sum: Float = 0
                let stride = Int(buffer.stride)
                for index in 0..<frameLength {
                    let value = channel[index * stride]
                    sum += value * value
                }
                let rms = sqrt(sum / Float(frameLength))
                let normalized = AudioLevelNormalizer.normalize(
                    rms: rms,
                    sensitivity: waveformSensitivity
                )
                onLevel(normalized)
            }
            if let data = converter.convert(buffer) { onPCMData(data) }
        }
        installedTap = true

        guard isCurrent() else { return }
        engine.prepare()
        guard isCurrent() else { return }
        try engine.start()
    }

    func stop() {
        guard let engine else { return }
        if installedTap {
            engine.inputNode.removeTap(onBus: 0)
            installedTap = false
        }
        engine.stop()
        self.engine = nil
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
