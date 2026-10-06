import AVFoundation
import Foundation

private final class SinkResults {
    private let lock = NSLock()
    private(set) var bytes = 0
    private(set) var blocks = 0
    private(set) var failures: [String] = []
    private(set) var firstPacketFrames: UInt32?
    func pcm(_ data: Data) { lock.lock(); defer { lock.unlock() }; bytes += data.count; blocks += 1 }
    func failure(_ value: String) { lock.lock(); defer { lock.unlock() }; failures.append(value) }
    func first(_ frames: UInt32) { lock.lock(); defer { lock.unlock() }; firstPacketFrames = frames }
    func snapshot() -> (bytes: Int, blocks: Int, failures: [String], frames: UInt32?) {
        lock.lock(); defer { lock.unlock() }; return (bytes, blocks, failures, firstPacketFrames)
    }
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
}
