import Foundation

@main
struct RecordingAudioDeliveryChecks {
    static func main() {
        var failures = 0
        var checks = 0
        func check(_ name: String, _ body: () -> Bool) {
            checks += 1
            if body() { print("PASS \(name)") }
            else { failures += 1; print("FAIL \(name)") }
        }
        check("GATE-01 pending target keeps first audio local then flushes in order") {
            var delivered: [Data] = []
            let gate = RecordingAudioDeliveryGate(onData: { delivered.append($0) }, onOverflow: {})
            gate.append(Data([1, 2])); gate.append(Data([3, 4]))
            guard delivered.isEmpty else { return false }
            gate.allowDelivery(); gate.append(Data([5, 6]))
            return delivered == [Data([1, 2]), Data([3, 4]), Data([5, 6])]
        }
        check("GATE-02 secure or canceled target never sends buffered or late audio") {
            var count = 0
            let gate = RecordingAudioDeliveryGate(onData: { _ in count += 1 }, onOverflow: {})
            gate.append(Data([1, 2])); gate.cancel(); gate.allowDelivery(); gate.append(Data([3, 4]))
            return count == 0
        }
        check("GATE-03 overflow fails once without leaking buffered audio") {
            var count = 0; var failures = 0
            let gate = RecordingAudioDeliveryGate(maximumBufferedBytes: 4,
                                                 onData: { _ in count += 1 }, onOverflow: { failures += 1 })
            gate.append(Data([1, 2, 3, 4])); gate.append(Data([5, 6]))
            gate.append(Data([7, 8])); gate.allowDelivery()
            return count == 0 && failures == 1
        }
        check("GATE-04 repeated readiness cannot duplicate first chunks") {
            var delivered = Data()
            let gate = RecordingAudioDeliveryGate(onData: { delivered.append($0) }, onOverflow: {})
            gate.append(Data([1, 2])); gate.allowDelivery(); gate.allowDelivery(); gate.append(Data())
            gate.append(Data([3, 4])); gate.cancel(); gate.append(Data([5, 6]))
            return delivered == Data([1, 2, 3, 4])
        }
        check("GATE-05 a fresh session cannot receive old canceled chunks") {
            var oldCount = 0; var newData = Data()
            let old = RecordingAudioDeliveryGate(onData: { _ in oldCount += 1 }, onOverflow: {})
            let fresh = RecordingAudioDeliveryGate(onData: { newData.append($0) }, onOverflow: {})
            old.append(Data([1, 2])); old.cancel(); fresh.allowDelivery()
            old.allowDelivery(); old.append(Data([3, 4])); fresh.append(Data([5, 6]))
            return oldCount == 0 && newData == Data([5, 6])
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
            guard group.wait(timeout: .now() + 2) == .success else { return false }
            gate.allowDelivery()
            return delivered == expected
        }
        print("\(checks - failures)/\(checks) passed; generated data only, no hardware or service")
        exit(failures == 0 ? 0 : 1)
    }
}
