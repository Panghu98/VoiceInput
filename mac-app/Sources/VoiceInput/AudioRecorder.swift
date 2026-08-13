import AVFoundation
import VoiceInputCore

final class AudioRecorder {
    private var engine: AVAudioEngine?
    var onLevel: ((Double) -> Void)?
    var onPCMData: ((Data) -> Void)?
    var waveformSensitivity: WaveformSensitivity = .low

    func start() throws {
        guard engine == nil else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw RecorderError.noInputDevice
        }
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        ), let converter = AVAudioConverter(from: format, to: targetFormat) else {
            throw RecorderError.unsupportedInputFormat
        }
        let waveformSensitivity = waveformSensitivity

        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let channel = buffer.floatChannelData?.pointee else { return }
            let frameLength = Int(buffer.frameLength)
            guard frameLength > 0 else { return }
            var sum: Float = 0
            for index in 0..<frameLength {
                let value = channel[index]
                sum += value * value
            }
            let rms = sqrt(sum / Float(frameLength))
            let normalized = AudioLevelNormalizer.normalize(
                rms: rms,
                sensitivity: waveformSensitivity
            )
            DispatchQueue.main.async { self?.onLevel?(normalized) }

            let ratio = targetFormat.sampleRate / format.sampleRate
            let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio))
            guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: max(capacity, 1)) else { return }
            var supplied = false
            var conversionError: NSError?
            let status = converter.convert(to: output, error: &conversionError) { _, inputStatus in
                guard !supplied else {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                supplied = true
                inputStatus.pointee = .haveData
                return buffer
            }
            guard status != .error, conversionError == nil,
                  output.frameLength > 0, let samples = output.int16ChannelData?.pointee else { return }
            let data = Data(bytes: samples, count: Int(output.frameLength) * MemoryLayout<Int16>.size)
            self?.onPCMData?(data)
        }

        engine.prepare()
        try engine.start()
        self.engine = engine
    }

    func stop() {
        guard let engine else { return }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        self.engine = nil
        onLevel?(0.03)
    }

    deinit { stop() }
}

enum RecorderError: LocalizedError {
    case noInputDevice
    case unsupportedInputFormat

    var errorDescription: String? {
        switch self {
        case .noInputDevice: "没有检测到可用的麦克风输入设备"
        case .unsupportedInputFormat: "当前麦克风格式无法转换为语音识别需要的格式"
        }
    }
}
