import AVFoundation
import VoiceInputAudioRing

/// Owns the realtime ring until both the engine and its receiver block release
/// it. Only receive() runs on the audio thread; all other work is off-thread.
final class RecorderSinkBridge {
    let format: AVAudioFormat
    private let ring: OpaquePointer
    private let buffer: AVAudioPCMBuffer
    private let converter: RecorderPCMConverter
    private let queue = DispatchQueue(label: "com.panghu.voiceinput.capture-convert", qos: .userInitiated)
    private var timer: DispatchSourceTimer?
    private var firstPacket = true
    private var reportedFailure = false
    private var finished = false
    private let onFirstPacket: (VICapturePacket) -> Void
    private let onPCM: (Data, Float) -> Void
    private let onFailure: (String) -> Void

    init?(format: AVAudioFormat, capacity: UInt32 = 64, maxFrames: UInt32 = 4096,
          onFirstPacket: @escaping (VICapturePacket) -> Void,
          onPCM: @escaping (Data, Float) -> Void,
          onFailure: @escaping (String) -> Void) {
        let buffers = format.isInterleaved ? 1 : format.channelCount
        let channels = format.isInterleaved ? format.channelCount : 1
        guard format.sampleRate.isFinite, format.sampleRate > 0,
              format.channelCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: maxFrames),
              let converter = RecorderPCMConverter(),
              let ring = VICaptureRingCreate(capacity, maxFrames, buffers, channels,
                                              format.streamDescription.pointee.mBytesPerFrame) else { return nil }
        self.format = format
        self.ring = ring
        self.buffer = buffer
        self.converter = converter
        self.onFirstPacket = onFirstPacket
        self.onPCM = onPCM
        self.onFailure = onFailure
    }

    // This body must remain a single C call: no Swift collections, locks,
    // logging, conversion, dispatch or heap allocation on the realtime thread.
    func receive(_ timestamp: UnsafePointer<AudioTimeStamp>, frames: UInt32,
                 buffers: UnsafePointer<AudioBufferList>) -> OSStatus {
        VICaptureRingPush(ring, timestamp, frames, buffers)
    }

    func startDraining() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: .milliseconds(2), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.drain() }
        self.timer = timer
        timer.resume()
    }

    /// Called before stopping the engine. A callback already copying a packet
    /// may finish; stopAndDrain waits for it before releasing or draining memory.
    func closeInput() { VICaptureRingClose(ring) }

    /// The engine must be stopped first. No callback admitted before closeInput
    /// can escape the barrier, and the ring remains retained by the sink block.
    func stopAndDrain() {
        closeInput()
        while !VICaptureRingProducerIdle(ring) { Thread.sleep(forTimeInterval: 0.0001) }
        timer?.cancel()
        timer = nil
        queue.sync {
            guard !finished else { return }
            drain()
            if let tail = converter.finish() { onPCM(tail, converter.rms) }
            if let reason = converter.failureReason { fail("conversion_" + reason.rawValue) }
            finished = true
        }
    }

    private func drain() {
        guard !finished else { return }
        while true {
            buffer.frameLength = buffer.frameCapacity
            var packet = VICapturePacket()
            guard VICaptureRingPop(ring, buffer.mutableAudioBufferList, &packet) else { break }
            buffer.frameLength = packet.frames
            if firstPacket {
                firstPacket = false
                onFirstPacket(packet)
            }
            if let data = converter.convert(buffer) {
                onPCM(data, converter.rms)
            } else if let reason = converter.failureReason {
                fail("conversion_" + reason.rawValue)
            }
        }
        switch VICaptureRingFailure(ring) {
        case VICaptureOverflow: fail("ring_overflow")
        case VICaptureInvalidBuffer: fail("buffer_format_changed")
        default: break
        }
    }

    private func fail(_ reason: String) {
        guard !reportedFailure else { return }
        reportedFailure = true
        closeInput()
        onFailure(reason)
    }

    deinit {
        timer?.cancel()
        VICaptureRingDestroy(ring)
    }
}
