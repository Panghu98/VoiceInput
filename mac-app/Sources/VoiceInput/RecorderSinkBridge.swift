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
    private let signalDiagnostics: RecorderSignalDiagnostics?

    init?(format: AVAudioFormat, capacity: UInt32 = 64, maxFrames: UInt32 = 4096,
          onFirstPacket: @escaping (VICapturePacket) -> Void,
          onDiagnostic: ((String, [String: String]) -> Void)? = nil,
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
        signalDiagnostics = onDiagnostic.map(RecorderSignalDiagnostics.init)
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
            if let tail = converter.finish() {
                signalDiagnostics?.recordConvertedSignal(converter.rms, isTail: true)
                onPCM(tail, converter.rms)
            }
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
            signalDiagnostics?.observeHardware(buffer, packet: packet)
            if let data = converter.convert(buffer) {
                signalDiagnostics?.recordConvertedSignal(converter.rms)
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

/// Worker-only metadata. Samples are inspected in place and never retained.
/// Multichannel RMS averages channel energy; mono downmix may cancel channels.
private final class RecorderSignalDiagnostics {
    private let emit: (String, [String: String]) -> Void
    private var hardwareBlocks: UInt64 = 0
    private var hardwareFrames: UInt64 = 0
    private var zeroBlocks: UInt64 = 0
    private var seenNonzero = false
    private var seenHardwareSignal = false
    private var seenConvertedSignal = false
    private var scanUnavailable = false
    private var lastPacket: VICapturePacket?

    init(_ emit: @escaping (String, [String: String]) -> Void) { self.emit = emit }

    func observeHardware(_ buffer: AVAudioPCMBuffer, packet: VICapturePacket) {
        guard !seenHardwareSignal || !seenConvertedSignal else { return }
        hardwareBlocks += 1
        hardwareFrames += UInt64(packet.frames)
        lastPacket = packet
        // Stop sample scanning as soon as the raw hardware crosses the threshold.
        guard !seenHardwareSignal, !scanUnavailable else { return }
        guard let level = Self.level(buffer) else {
            scanUnavailable = true
            emit("capture.hardware_signal_unavailable", ["common_format": String(buffer.format.commonFormat.rawValue)])
            return
        }
        if !level.nonzero { zeroBlocks += 1 }
        if level.nonzero, !seenNonzero {
            seenNonzero = true
            emit("capture.first_hardware_nonzero", metadata(packet))
        }
        if level.rms > 0.001 {
            seenHardwareSignal = true
            emit("capture.first_hardware_signal", metadata(packet))
        }
    }

    func recordConvertedSignal(_ rms: Float, isTail: Bool = false) {
        guard !seenConvertedSignal, rms.isFinite, rms > 0.001, let lastPacket else { return }
        seenConvertedSignal = true
        var values = metadata(lastPacket)
        values["is_tail"] = String(isTail)
        emit("capture.first_converted_signal", values)
    }

    private func metadata(_ packet: VICapturePacket) -> [String: String] {
        let callbackTime = AVAudioTime.seconds(forHostTime: packet.callbackHostTime)
        var values = ["hardware_blocks": String(hardwareBlocks), "hardware_frames": String(hardwareFrames),
                      "zero_blocks": String(zeroBlocks),
                      "callback_to_worker_ms": String(format: "%.2f", (AVAudioTime.seconds(forHostTime: mach_absolute_time()) - callbackTime) * 1_000)]
        if packet.hostTime > 0 {
            values["capture_to_callback_ms"] = String(format: "%.2f", (callbackTime - AVAudioTime.seconds(forHostTime: packet.hostTime)) * 1_000)
        }
        return values
    }

    private static func level(_ buffer: AVAudioPCMBuffer) -> (nonzero: Bool, rms: Double)? {
        let kind = buffer.format.commonFormat
        let sampleBytes: Int
        switch kind {
        case .pcmFormatFloat32, .pcmFormatInt32: sampleBytes = 4
        case .pcmFormatFloat64: sampleBytes = 8
        case .pcmFormatInt16: sampleBytes = 2
        default: return nil
        }
        var sum = 0.0
        var count = 0
        var nonzero = false
        for audio in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            let samples = Int(buffer.frameLength) * Int(audio.mNumberChannels)
            guard let memory = audio.mData, samples * sampleBytes <= Int(audio.mDataByteSize) else { return nil }
            for index in 0..<samples {
                let sample: Double
                switch kind {
                case .pcmFormatFloat32: sample = Double(memory.assumingMemoryBound(to: Float.self)[index])
                case .pcmFormatFloat64: sample = memory.assumingMemoryBound(to: Double.self)[index]
                case .pcmFormatInt16: sample = Double(memory.assumingMemoryBound(to: Int16.self)[index]) / 32_768
                case .pcmFormatInt32: sample = Double(memory.assumingMemoryBound(to: Int32.self)[index]) / 2_147_483_648
                default: return nil
                }
                guard sample.isFinite else { return nil }
                nonzero = nonzero || sample != 0
                sum += sample * sample
            }
            count += samples
        }
        guard count > 0, sum.isFinite else { return nil }
        return (nonzero, sqrt(sum / Double(count)))
    }
}
