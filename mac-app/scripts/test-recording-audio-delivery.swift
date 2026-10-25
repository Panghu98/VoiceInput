import Foundation

@main
struct RecordingAudioDeliveryChecks {
    static func main() {
        var failures = 0
        var checks = 0
        func check(_ name: String, _ body: () -> Bool) {
            checks += 1
            let startedAt = ProcessInfo.processInfo.systemUptime
            let passed = body()
            let elapsedMilliseconds = (ProcessInfo.processInfo.systemUptime - startedAt) * 1_000
            let timing = String(format: "%.3f", elapsedMilliseconds)
            if passed { print("通过 \(name); duration_ms=\(timing)") }
            else { failures += 1; print("失败 \(name); duration_ms=\(timing)") }
        }
        // UT-PCM / REQ-007: count unique PCM delivered by this session, including its tail.
        check("GATE-01 pending target keeps first audio local then flushes in order") {
            var delivered: [Data] = []
            let gate = RecordingAudioDeliveryGate(onData: { delivered.append($0) }, onOverflow: {})
            gate.append(Data([1, 2])); gate.append(Data([3, 4]))
            guard delivered.isEmpty, gate.deliveredPCMByteCount == 0 else { return false }
            gate.allowDelivery()
            guard gate.deliveredPCMByteCount == 4 else { return false }
            gate.append(Data([5, 6]))
            return delivered == [Data([1, 2]), Data([3, 4]), Data([5, 6])]
                && gate.deliveredPCMByteCount == 6
        }
        check("GATE-02 secure or canceled target never sends buffered or late audio") {
            var count = 0
            let gate = RecordingAudioDeliveryGate(onData: { _ in count += 1 }, onOverflow: {})
            gate.append(Data([1, 2])); gate.cancel(); gate.allowDelivery(); gate.append(Data([3, 4]))
            return count == 0 && gate.deliveredPCMByteCount == 0
        }
        check("GATE-03 overflow fails once without leaking buffered audio") {
            var count = 0; var failures = 0
            let gate = RecordingAudioDeliveryGate(maximumBufferedBytes: 4,
                                                 onData: { _ in count += 1 }, onOverflow: { failures += 1 })
            gate.append(Data([1, 2, 3, 4])); gate.append(Data([5, 6]))
            gate.append(Data([7, 8])); gate.allowDelivery()
            return count == 0 && failures == 1 && gate.deliveredPCMByteCount == 0
        }
        check("GATE-04 repeated readiness cannot duplicate first chunks") {
            var delivered = Data()
            let gate = RecordingAudioDeliveryGate(onData: { delivered.append($0) }, onOverflow: {})
            gate.append(Data([1, 2])); gate.allowDelivery(); gate.allowDelivery(); gate.append(Data())
            guard gate.deliveredPCMByteCount == 2 else { return false }
            gate.append(Data([3, 4])); gate.cancel(); gate.append(Data([5, 6]))
            return delivered == Data([1, 2, 3, 4]) && gate.deliveredPCMByteCount == 4
        }
        check("GATE-05 a fresh session cannot receive old canceled chunks") {
            var oldCount = 0; var newData = Data()
            let old = RecordingAudioDeliveryGate(onData: { _ in oldCount += 1 }, onOverflow: {})
            let fresh = RecordingAudioDeliveryGate(onData: { newData.append($0) }, onOverflow: {})
            old.append(Data([1, 2])); old.allowDelivery(); old.cancel()
            guard old.deliveredPCMByteCount == 2, fresh.deliveredPCMByteCount == 0 else { return false }
            fresh.allowDelivery()
            old.allowDelivery(); old.append(Data([3, 4])); fresh.append(Data([5, 6]))
            return oldCount == 1 && newData == Data([5, 6])
                && old.deliveredPCMByteCount == 2 && fresh.deliveredPCMByteCount == 2
        }
        check("GATE-06 concurrent readiness preserves a serial producer's complete stream") {
            let expected = (0..<1_000).map { Data([UInt8($0 % 256), UInt8($0 / 256)]) }
            var delivered: [Data] = []
            let gate = RecordingAudioDeliveryGate(onData: { delivered.append($0) }, onOverflow: {})
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global().async {
                for chunk in expected { gate.append(chunk) }
                group.leave()
            }
            group.enter()
            DispatchQueue.global().async { gate.allowDelivery(); group.leave() }
            var previousSnapshot = 0
            var snapshotsAreValid = true
            // Read outside onData: delivery callbacks must never reenter the gate's lock.
            for _ in 0..<1_000 {
                let snapshot = gate.deliveredPCMByteCount
                snapshotsAreValid = snapshotsAreValid && snapshot >= previousSnapshot
                    && snapshot <= 2_000 && snapshot.isMultiple(of: 2)
                previousSnapshot = snapshot
            }
            guard group.wait(timeout: .now() + 2) == .success else { return false }
            gate.allowDelivery()
            return delivered == expected && snapshotsAreValid && gate.deliveredPCMByteCount == 2_000
        }
        check("GATE-07 final snapshot includes short tail and remains readable after cancel") {
            var deliveredBytes = 0
            let gate = RecordingAudioDeliveryGate(onData: { deliveredBytes += $0.count }, onOverflow: {})
            gate.append(Data(repeating: 0, count: 32_000))
            gate.allowDelivery()
            gate.append(Data(repeating: 0, count: 16_000))
            guard gate.deliveredPCMByteCount == 48_000 else { return false }
            gate.append(Data(repeating: 0, count: 320))
            gate.cancel()
            let finalSnapshot = gate.deliveredPCMByteCount
            gate.allowDelivery(); gate.append(Data(repeating: 0, count: 320))
            return deliveredBytes == 48_320 && finalSnapshot == 48_320
                && gate.deliveredPCMByteCount == finalSnapshot
        }
        print("\(checks - failures)/\(checks) 通过；仅使用生成数据，不访问硬件或服务")
        exit(failures == 0 ? 0 : 1)
    }
}
