import AVFoundation

/// Used by one input tap. Its source format follows delivered buffers, because
/// opening a Bluetooth microphone can change the device's sample rate/channels.
final class RecorderPCMConverter {
    enum FailureReason: String {
        case invalidFormat = "invalid_format"
        case unsupportedFormat = "unsupported_format"
        case allocationFailed = "allocation_failed"
        case conversionFailed = "conversion_failed"
    }

    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?
    private(set) var failureReason: FailureReason?
    private(set) var rms: Float = 0

    init?() {
        guard let format = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: 16_000,
            channels: 1,
            interleaved: true
        ) else { return nil }
        targetFormat = format
    }

    func convert(_ buffer: AVAudioPCMBuffer) -> Data? {
        failureReason = nil
        rms = 0
        let format = buffer.format
        guard buffer.frameLength > 0 else { return nil }
        guard format.sampleRate.isFinite, format.sampleRate > 0, format.channelCount > 0 else {
            failureReason = .invalidFormat
            return nil
        }
        if converter?.inputFormat.isEqual(format) != true {
            converter = AVAudioConverter(from: format, to: targetFormat)
        }
        guard let converter else {
            failureReason = .unsupportedFormat
            return nil
        }

        let ratio = targetFormat.sampleRate / format.sampleRate
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio))
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: max(capacity, 1)) else {
            failureReason = .allocationFailed
            return nil
        }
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
        guard status != .error, conversionError == nil else {
            failureReason = .conversionFailed
            return nil
        }
        // A resampler may need more input before it emits its first samples.
        guard output.frameLength > 0, let samples = output.int16ChannelData?.pointee else { return nil }
        // Meter the canonical PCM, including when the input node emits Int16
        // rather than Float32. A valid silent buffer is still valid input.
        var sum = 0.0
        for index in 0..<Int(output.frameLength) {
            let value = Double(samples[index]) / 32_768
            sum += value * value
        }
        rms = Float(sqrt(sum / Double(output.frameLength)))
        return Data(bytes: samples, count: Int(output.frameLength) * MemoryLayout<Int16>.size)
    }
}
