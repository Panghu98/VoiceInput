import AVFoundation
import Foundation

// Generated buffers only. Does not enumerate, open or record any audio device.
// Compile with Sources/VoiceInput/RecorderPCMConverter.swift.
@main private struct RecorderBluetoothFormatTests {
    enum Failure: Error { case assertion(String) }

    static func main() {
        let startedAt = Date()
        do {
            guard let converter = RecorderPCMConverter() else { throw Failure.assertion("missing target format") }
            let formats: [(AVAudioCommonFormat, Bool)] = [
                (.pcmFormatFloat32, false), (.pcmFormatInt16, true),
                (.pcmFormatInt16, false), (.pcmFormatFloat32, true),
            ]
            for (index, item) in formats.enumerated() {
                guard let format = AVAudioFormat(commonFormat: item.0, sampleRate: 16_000,
                                                  channels: 1, interleaved: item.1),
                      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600) else {
                    throw Failure.assertion("missing fixture format")
                }
                buffer.frameLength = 1_600
                if let floats = buffer.floatChannelData?.pointee {
                    for frame in 0..<1_600 { floats[frame] = 0.25 }
                } else if let samples = buffer.int16ChannelData?.pointee {
                    for frame in 0..<1_600 { samples[frame] = 8_192 }
                } else { throw Failure.assertion("unwritable fixture") }
                guard let data = converter.convert(buffer), data.count == 3_200,
                      converter.failureReason == nil, abs(converter.rms - 0.25) < 0.0001 else {
                    throw Failure.assertion("16 kHz PCM or meter failed for format \(index)")
                }
                print("PASS BTPCM-00\(index + 1) 16 kHz mono \(item.0 == .pcmFormatInt16 ? "Int16" : "Float32"), interleaved=\(item.1), 3200 bytes, RMS 0.25")
            }
            guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                              channels: 1, interleaved: true),
                  let silent = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1_600),
                  let samples = silent.int16ChannelData?.pointee else { throw Failure.assertion("missing silent format") }
            silent.frameLength = 1_600
            for frame in 0..<1_600 { samples[frame] = 0 }
            guard let data = converter.convert(silent), data.count == 3_200,
                  data.allSatisfy({ $0 == 0 }), converter.rms == 0, converter.failureReason == nil else {
                throw Failure.assertion("valid silence was rejected or retained prior RMS")
            }
            print("PASS BTPCM-005 valid silent PCM survives and resets RMS")
            silent.frameLength = 0
            guard converter.convert(silent) == nil, converter.rms == 0, converter.failureReason == nil else {
                throw Failure.assertion("empty buffer was mistaken for a conversion failure")
            }
            print("PASS BTPCM-006 empty buffer is not an audio-converter error")
            print(String(format: "6/6 passed, total %.3fs; generated PCM only, no audio device opened", Date().timeIntervalSince(startedAt)))
        } catch {
            print("FAIL \(error)")
            exit(1)
        }
    }
}
