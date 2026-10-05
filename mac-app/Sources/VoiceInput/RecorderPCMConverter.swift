import AVFoundation

/// Used by one input tap. Its source format follows delivered buffers, because
/// opening a Bluetooth microphone can change the device's sample rate/channels.
final class RecorderPCMConverter {
    private let targetFormat: AVAudioFormat
    private var converter: AVAudioConverter?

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
        let format = buffer.format
        guard buffer.frameLength > 0, format.sampleRate.isFinite,
              format.sampleRate > 0, format.channelCount > 0 else { return nil }
        if converter?.inputFormat.isEqual(format) != true {
            converter = AVAudioConverter(from: format, to: targetFormat)
        }
        guard let converter else { return nil }

        let ratio = targetFormat.sampleRate / format.sampleRate
        let capacity = AVAudioFrameCount(ceil(Double(buffer.frameLength) * ratio))
        guard let output = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: max(capacity, 1)) else { return nil }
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
              output.frameLength > 0, let samples = output.int16ChannelData?.pointee else { return nil }
        return Data(bytes: samples, count: Int(output.frameLength) * MemoryLayout<Int16>.size)
    }
}
