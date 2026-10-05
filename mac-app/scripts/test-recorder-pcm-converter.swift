import AVFoundation
import Foundation

// Compile with Sources/VoiceInput/RecorderPCMConverter.swift.
// Uses generated PCM and the system converter, without opening any audio device.
@main private struct RecorderPCMConverterTests {
    enum Failure: Error { case assertion(String) }

    static func main() {
        let start = Date()
        do {
            guard let converter = RecorderPCMConverter() else { throw Failure.assertion("target format unavailable") }
            let formats: [(Double, AVAudioChannelCount, Bool)] = [
                (24_000, 1, false),
                (48_000, 2, false),
                (44_100, 2, false),
                (24_000, 1, false),
                (48_000, 2, true),
                (48_000, 2, false),
            ]
            for (index, item) in formats.enumerated() {
                let buffer = try makeBuffer(rate: item.0, channels: item.1, interleaved: item.2)
                guard let data = converter.convert(buffer) else {
                    throw Failure.assertion("conversion \(index + 1) returned no PCM")
                }
                // A new resampler retains a few trailing frames for its filter.
                // Bound that startup delay to 25 ms; subsequent packets must keep
                // the full 100 ms duration at 16 kHz mono int16.
                guard (2_400...3_200).contains(data.count), data.count.isMultiple(of: 2) else {
                    throw Failure.assertion("conversion \(index + 1) returned invalid initial size \(data.count)")
                }
                let samples = data.withUnsafeBytes { bytes in
                    stride(from: 0, to: bytes.count, by: 2).map {
                        Int16(littleEndian: bytes.loadUnaligned(fromByteOffset: $0, as: Int16.self))
                    }
                }
                // Ignore the resampler's initial filter transient.
                let steady = samples.dropFirst(128).dropLast(128)
                let average = steady.reduce(0.0) { $0 + Double($1) } / Double(steady.count)
                guard abs(average - 8_192) < 8 else {
                    throw Failure.assertion("conversion \(index + 1) altered PCM amplitude: \(average)")
                }
                guard let next = converter.convert(buffer), next.count == 3_200 else {
                    throw Failure.assertion("conversion \(index + 1) did not retain full packet duration after priming")
                }
                print("PASS PCM-00\(index + 1) \(Int(item.0)) Hz, \(item.1) channels, interleaved=\(item.2) -> \(data.count / 2) initial and 1600 steady mono int16 frames")
            }

            let empty = try makeBuffer(rate: 24_000, channels: 1, interleaved: false)
            empty.frameLength = 0
            guard converter.convert(empty) == nil else { throw Failure.assertion("empty input produced PCM") }
            print("PASS PCM-007 empty input emits no PCM")

            let silence = try makeBuffer(rate: 44_100, channels: 2, interleaved: false, amplitude: 0)
            guard let silentData = converter.convert(silence), (2_400...3_200).contains(silentData.count),
                  silentData.allSatisfy({ $0 == 0 }) else {
                throw Failure.assertion("format change retained samples from previous converter")
            }
            print("PASS PCM-008 format change clears prior converter samples")
            print(String(format: "8/8 passed, total %.3fs; generated PCM only, no audio device opened", Date().timeIntervalSince(start)))
        } catch {
            print("FAIL \(error)")
            exit(1)
        }
    }

    private static func makeBuffer(rate: Double, channels: AVAudioChannelCount,
                                   interleaved: Bool, amplitude: Float = 0.25) throws -> AVAudioPCMBuffer {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                                         channels: channels, interleaved: interleaved),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate / 10)),
              let channelData = buffer.floatChannelData else { throw Failure.assertion("fixture format unavailable") }
        buffer.frameLength = buffer.frameCapacity
        for channel in 0..<Int(channels) {
            let pointer = interleaved ? channelData[0].advanced(by: channel) : channelData[channel]
            for frame in 0..<Int(buffer.frameLength) { pointer[frame * Int(buffer.stride)] = amplitude }
        }
        return buffer
    }
}
