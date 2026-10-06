import Foundation

@main
struct DoubaoImmediateSendTests {
    static func main() throws {
        var failures = 0
        var count = 0
        func check(_ passed: Bool, _ name: String) {
            count += 1
            if !passed { failures += 1 }
            print("\(passed ? "PASS" : "FAIL") \(name)")
        }
        func bytes(_ actions: [DoubaoRealtimeASRSendAction]) -> Data {
            actions.reduce(into: Data()) { output, action in
                if case .audio(let data, _) = action { output.append(data) }
            }
        }
        let first = Data([1, 2, 3, 4])
        var ready = DoubaoRealtimeASRSendGate()
        check(ready.markSessionReady().isEmpty && ready.append(first) == [.audio(first, isFinal: false)], "ASR-001 ready first short PCM is immediate")
        check(ready.requestFinish() == [.audio(Data(), isFinal: true)], "ASR-002 drained stream ends with exactly one empty final")
        check(ready.requestFinish().isEmpty && ready.append(first).isEmpty && ready.markSessionReady().isEmpty, "ASR-003 finish is idempotent and rejects late audio")

        var pending = DoubaoRealtimeASRSendGate(packetSize: 4)
        let source = Data((0..<12).map(UInt8.init))
        let beforeReady = pending.append(Data(source.prefix(3))) + pending.append(Data(source.dropFirst(3).prefix(6)))
        let released = pending.markSessionReady()
        check(beforeReady.isEmpty && bytes(released) == source.prefix(9) && released.count == 3, "ASR-004 handshake holds then releases all bytes including short tail")
        check(pending.append(Data(source.suffix(3))) == [.audio(Data(source.suffix(3)), isFinal: false)], "ASR-005 subsequent small PCM does not wait for next append")

        var early = DoubaoRealtimeASRSendGate(packetSize: 4)
        let buffered = early.append(source) + early.requestFinish()
        let finished = early.markSessionReady()
        check(buffered.isEmpty && bytes(finished) == source && finished.last == .audio(Data(), isFinal: true) && finished.count == 4, "ASR-006 finish before handshake releases complete audio then final")

        var exact = DoubaoRealtimeASRSendGate(packetSize: 4)
        _ = exact.markSessionReady()
        check(exact.append(Data(source.prefix(4))) == [.audio(Data(source.prefix(4)), isFinal: false)] && exact.requestFinish() == [.audio(Data(), isFinal: true)], "ASR-007 exact packet is not held for final")

        var empty = DoubaoRealtimeASRSendGate()
        _ = empty.markSessionReady()
        check(empty.append(Data()).isEmpty && empty.requestFinish() == [.audio(Data(), isFinal: true)] && empty.requestFinish().isEmpty, "ASR-008 empty finish emits one terminal frame")

        let terminal = try DoubaoASRFrameBuilder.audioPacket(Data(), isFinal: true)
        let size = terminal.dropFirst(4).prefix(4).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let decodedTerminal = try DoubaoGzip.decompress(Data(terminal.dropFirst(8)))
        check(Array(terminal.prefix(4)) == [0x11, 0x22, 0x01, 0] && size == terminal.count - 8 && decodedTerminal.isEmpty, "ASR-009 empty terminal is gzip payload with final flags")

        var conserved = true
        for size in [1, 2, 17, 320, 3200] {
            for handshakeAt in [0, 1, 7, 99] {
                var gate = DoubaoRealtimeASRSendGate(packetSize: size)
                let samples = Data((0..<20003).map { UInt8($0 % 251) })
                var actions: [DoubaoRealtimeASRSendAction] = []
                if handshakeAt == 0 { actions += gate.markSessionReady() }
                var offset = 0
                var index = 0
                while offset < samples.count {
                    let length = min(1 + (index * 313) % 3701, samples.count - offset)
                    actions += gate.append(Data(samples[offset..<(offset + length)]))
                    offset += length
                    index += 1
                    if index == handshakeAt { actions += gate.markSessionReady() }
                }
                actions += gate.requestFinish()
                actions += gate.markSessionReady()
                let finals = actions.filter { if case .audio(_, let final) = $0 { return final }; return false }
                let bounded = actions.allSatisfy { if case .audio(let data, _) = $0 { return data.count <= size }; return false }
                conserved = conserved && bytes(actions) == samples && finals.count == 1 && bounded
            }
        }
        check(conserved, "ASR-010 split boundaries preserve every byte exactly once and final last")
        print("Doubao immediate send: \(count - failures)/\(count) passed; no microphone or service used")
        if failures != 0 { exit(1) }
    }
}
