import AVFoundation
import Foundation

private final class SinkResults {
    private let lock = NSLock()
    private(set) var bytes = 0
    private(set) var blocks = 0
    private(set) var failures: [String] = []
    private(set) var firstPacketFrames: UInt32?
    private var audio = Data()
    private var events: [(String, [String: String])] = []
    func pcm(_ data: Data) { lock.lock(); defer { lock.unlock() }; bytes += data.count; blocks += 1; audio.append(data) }
    func diagnostic(_ event: String, _ metadata: [String: String]) {
        lock.lock(); defer { lock.unlock() }; events.append((event, metadata))
    }
    func failure(_ value: String) { lock.lock(); defer { lock.unlock() }; failures.append(value) }
    func first(_ frames: UInt32) { lock.lock(); defer { lock.unlock() }; firstPacketFrames = frames }
    func snapshot() -> (bytes: Int, blocks: Int, failures: [String], frames: UInt32?) {
        lock.lock(); defer { lock.unlock() }; return (bytes, blocks, failures, firstPacketFrames)
    }
    func diagnostics() -> [(String, [String: String])] { lock.lock(); defer { lock.unlock() }; return events }
    func pcmSnapshot() -> Data { lock.lock(); defer { lock.unlock() }; return audio }
}
private enum SinkTestError: Error { case failed(String) }
private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw SinkTestError.failed(message) }
}

@main private struct SinkTests {
    static func main() {
        var failed = 0
        let tests: [(String, () throws -> Void)] = [
            ("SINK-001 5ms hardware blocks deliver first PCM without accumulation", { try shortBlocks(milliseconds: 5) }),
            ("SINK-002 10ms hardware blocks deliver first PCM without accumulation", { try shortBlocks(milliseconds: 10) }),
            ("SINK-003 20ms hardware blocks deliver first PCM without accumulation", { try shortBlocks(milliseconds: 20) }),
            ("SINK-004 shutdown drains all accepted audio and rejects late callbacks", stoppedTail),
            ("SINK-005 a full ring fails explicitly without overwriting captured audio", overflow),
            ("SINK-006 a changed buffer layout fails explicitly", wrongLayout),
            ("SINK-007 UT-001 静音后原始与转换信号相差至多一块，诊断不改变 PCM", signalDiagnostics),
            ("SINK-008 UT-001 全静音不误报信号，PCM 与尾帧完整", silentDiagnostics),
            ("SINK-009 UT-001 尾帧首次出现信号时保留最后硬件块和尾帧标记", tailSignal),
        ]
        for (name, test) in tests {
            let start = Date()
            do { try test(); print(String(format: "PASS %@ (%.3fs)", name, Date().timeIntervalSince(start))) }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        print("\(tests.count - failed)/\(tests.count) passed; synthesized buffers only, no audio hardware or network")
        exit(failed == 0 ? 0 : 1)
    }

    static func fixture(rate: Double = 16_000, channels: UInt32 = 1,
                        commonFormat: AVAudioCommonFormat = .pcmFormatInt16,
                        interleaved: Bool = true, frames: UInt32) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(commonFormat: commonFormat, sampleRate: rate,
                                   channels: channels, interleaved: interleaved)!
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for audio in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            if commonFormat == .pcmFormatInt16 {
                audio.mData!.assumingMemoryBound(to: Int16.self).initialize(repeating: 1000, count: Int(audio.mDataByteSize) / 2)
            } else {
                audio.mData!.assumingMemoryBound(to: Float.self).initialize(repeating: 0.25, count: Int(audio.mDataByteSize) / 4)
            }
        }
        return buffer
    }

    static func make(_ format: AVAudioFormat, capacity: UInt32 = 64, results: SinkResults) -> RecorderSinkBridge {
        RecorderSinkBridge(format: format, capacity: capacity,
                           onFirstPacket: { results.first($0.frames) },
                           onPCM: { data, _ in results.pcm(data) },
                           onFailure: results.failure)!
    }
    @discardableResult static func feed(_ bridge: RecorderSinkBridge, _ buffer: AVAudioPCMBuffer) -> OSStatus {
        var time = AudioTimeStamp()
        return bridge.receive(&time, frames: buffer.frameLength, buffers: buffer.audioBufferList)
    }
    static func shortBlocks(milliseconds: UInt32) throws {
        // Int16 Bluetooth-like input, Float32 48k mono, and Float32 44.1k stereo.
        for (rate, channels, kind, interleaved) in [(16_000.0, UInt32(1), AVAudioCommonFormat.pcmFormatInt16, true),
                                                   (48_000.0, UInt32(1), .pcmFormatFloat32, false),
                                                   (44_100.0, UInt32(2), .pcmFormatFloat32, false)] {
            let frames = UInt32(rate * Double(milliseconds) / 1000)
            let buffer = fixture(rate: rate, channels: channels, commonFormat: kind, interleaved: interleaved, frames: frames)
            let results = SinkResults()
            let bridge = make(buffer.format, results: results)
            bridge.startDraining()
            try expect(feed(bridge, buffer) == noErr, "input failed")
            let deadline = Date().addingTimeInterval(0.15)
            while results.snapshot().blocks == 0 && Date() < deadline { Thread.sleep(forTimeInterval: 0.001) }
            try expect(results.snapshot().blocks > 0, "a single \(milliseconds)ms block at \(rate)Hz did not emit PCM")
            for _ in 0..<19 { try expect(feed(bridge, buffer) == noErr, "subsequent input failed") }
            bridge.stopAndDrain()
            let value = results.snapshot()
            let expected = Double(frames * 20) / rate * 16_000
            try expect(value.failures.isEmpty && value.frames == frames, "wrong first packet or conversion failure")
            try expect(abs(Double(value.bytes / 2) - expected) <= 2, "lost resampler tail: \(rate)Hz \(value.bytes / 2) frames vs \(expected)")
        }
    }
    static func stoppedTail() throws {
        let buffer = fixture(frames: 80)
        let results = SinkResults()
        let bridge = make(buffer.format, results: results)
        for _ in 0..<7 { try expect(feed(bridge, buffer) == noErr, "accepted input failed") }
        bridge.stopAndDrain()
        try expect(results.snapshot().bytes == 7 * 80 * 2, "stop discarded queued PCM")
        feed(bridge, buffer)
        bridge.stopAndDrain()
        try expect(results.snapshot().bytes == 7 * 80 * 2, "callback after close was admitted")
    }
    static func overflow() throws {
        let buffer = fixture(frames: 80)
        let results = SinkResults()
        let bridge = make(buffer.format, capacity: 2, results: results)
        feed(bridge, buffer); feed(bridge, buffer)
        try expect(feed(bridge, buffer) != noErr, "overflow was silently accepted")
        bridge.stopAndDrain()
        let value = results.snapshot()
        try expect(value.bytes == 320 && value.failures == ["ring_overflow"], "overflow lost accepted frames or failed to report once")
    }
    static func wrongLayout() throws {
        let mono = fixture(frames: 80)
        let stereo = fixture(channels: 2, commonFormat: .pcmFormatFloat32, interleaved: false, frames: 80)
        let results = SinkResults()
        let bridge = make(mono.format, results: results)
        try expect(feed(bridge, stereo) != noErr, "changed buffer layout accepted")
        bridge.stopAndDrain()
        try expect(results.snapshot().failures == ["buffer_format_changed"], "changed format did not fail explicitly")
    }

    static func signalFixture(rate: Double = 24_000, channels: UInt32 = 1,
                              kind: AVAudioCommonFormat = .pcmFormatFloat32,
                              interleaved: Bool = false, amplitude: Double) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(commonFormat: kind, sampleRate: rate, channels: channels, interleaved: interleaved)!
        let frames = UInt32(rate / 50) // The AirPods case is 480 frames at 24 kHz.
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        for audio in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            let count = Int(frames * audio.mNumberChannels)
            switch kind {
            case .pcmFormatFloat32: audio.mData!.assumingMemoryBound(to: Float.self).initialize(repeating: Float(amplitude), count: count)
            case .pcmFormatFloat64: audio.mData!.assumingMemoryBound(to: Double.self).initialize(repeating: amplitude, count: count)
            case .pcmFormatInt16: audio.mData!.assumingMemoryBound(to: Int16.self).initialize(repeating: Int16(amplitude * 32_768), count: count)
            case .pcmFormatInt32: audio.mData!.assumingMemoryBound(to: Int32.self).initialize(repeating: Int32(amplitude * 2_147_483_648), count: count)
            default: fatalError("unsupported fixture")
            }
        }
        return buffer
    }

    static func signalDiagnostics() throws {
        let formats: [(Double, UInt32, AVAudioCommonFormat, Bool)] = [
            (24_000, 1, .pcmFormatFloat32, false),
            (16_000, 1, .pcmFormatInt16, true),
            (48_000, 2, .pcmFormatFloat32, true),
            (24_000, 2, .pcmFormatFloat64, false),
            (24_000, 2, .pcmFormatInt32, true),
        ]
        for (rate, channels, kind, interleaved) in formats {
            let results = SinkResults()
            let controlResults = SinkResults()
            let amplitudes = [0.0, 0, 0, 0.0001, 0.25, 0.25, -0.5, 0, 0.25]
            let buffers = amplitudes.map { signalFixture(rate: rate, channels: channels, kind: kind,
                                                        interleaved: interleaved, amplitude: $0) }
            let bridge = RecorderSinkBridge(format: buffers[0].format, onFirstPacket: { results.first($0.frames) },
                onDiagnostic: results.diagnostic, onPCM: { data, _ in results.pcm(data) }, onFailure: results.failure)!
            // The control follows the existing bridge path without diagnostics.
            let control = make(buffers[0].format, results: controlResults)
            for buffer in buffers {
                try expect(feed(bridge, buffer) == noErr, "signal fixture rejected")
                try expect(feed(control, buffer) == noErr, "control fixture rejected")
            }
            bridge.stopAndDrain()
            control.stopAndDrain()
            let expectedPCM = controlResults.pcmSnapshot()
            let events = results.diagnostics()
            let nonzero = events.filter { $0.0 == "capture.first_hardware_nonzero" }
            let raw = events.filter { $0.0 == "capture.first_hardware_signal" }
            let converted = events.filter { $0.0 == "capture.first_converted_signal" }
            try expect(nonzero.count == 1 && raw.count == 1 && converted.count == 1,
                       "missing or repeated raw/converted signal diagnostic at \(rate) Hz format \(kind.rawValue)")
            try expect(nonzero[0].1["hardware_blocks"] == "4" && nonzero[0].1["zero_blocks"] == "3",
                       "quiet nonzero input was mistaken for silence or threshold crossing")
            try expect(raw[0].1["hardware_blocks"] == "5" && raw[0].1["zero_blocks"] == "3",
                       "raw threshold did not match the first loud hardware block")
            let rawBlock = Int(raw[0].1["hardware_blocks"] ?? "") ?? -1
            let convertedBlock = Int(converted[0].1["hardware_blocks"] ?? "") ?? -1
            try expect(convertedBlock >= rawBlock && convertedBlock <= rawBlock + 1,
                       "conversion delayed the signal by more than one hardware block")
            try expect(converted[0].1["is_tail"] == "false", "regular converted signal was marked as tail")
            try expect(raw[0].1["hardware_frames"] == String(buffers[0].frameLength * 5), "wrong accumulated frame count")
            try expect(events.allSatisfy { event in event.1.allSatisfy {
                Double($0.value) != nil || ($0.key == "is_tail" && Bool($0.value) != nil)
            } }, "diagnostic leaked unexpected metadata")
            try expect(results.pcmSnapshot() == expectedPCM && results.snapshot().failures.isEmpty,
                       "diagnostics changed PCM bytes, order, or tail at \(rate)Hz format \(kind.rawValue): actual \(results.snapshot().bytes), expected \(expectedPCM.count)")
            try expect(results.snapshot().bytes == amplitudes.count * 320 * 2, "20 ms blocks lost samples")
        }
    }

    static func silentDiagnostics() throws {
        let results = SinkResults()
        let buffer = signalFixture(amplitude: 0)
        let bridge = RecorderSinkBridge(format: buffer.format, onFirstPacket: { results.first($0.frames) },
            onDiagnostic: results.diagnostic, onPCM: { data, _ in results.pcm(data) }, onFailure: results.failure)!
        for _ in 0..<5 { try expect(feed(bridge, buffer) == noErr, "silent fixture rejected") }
        bridge.stopAndDrain()
        try expect(results.diagnostics().isEmpty, "silent input produced a signal event")
        try expect(results.pcmSnapshot() == Data(repeating: 0, count: 5 * 320 * 2)
                   && results.snapshot().failures.isEmpty, "silent PCM was filtered or tail lost")
    }

    static func tailSignal() throws {
        let results = SinkResults()
        let buffer = signalFixture(amplitude: 0.25)
        buffer.frameLength = 8 // Shorter than the 24-to-16 kHz resampler's initial delay.
        let bridge = RecorderSinkBridge(format: buffer.format, onFirstPacket: { results.first($0.frames) },
            onDiagnostic: results.diagnostic, onPCM: { data, _ in results.pcm(data) }, onFailure: results.failure)!
        try expect(feed(bridge, buffer) == noErr, "tail fixture rejected")
        bridge.stopAndDrain()
        let converted = results.diagnostics().filter { $0.0 == "capture.first_converted_signal" }
        try expect(converted.count == 1 && converted[0].1["is_tail"] == "true"
                   && converted[0].1["hardware_blocks"] == "1" && converted[0].1["hardware_frames"] == "8",
                   "tail signal lost its last hardware block or tail marker")
        try expect(results.snapshot().bytes > 0 && results.snapshot().failures.isEmpty, "tail signal PCM was lost")
    }
}
