import Foundation

// Compile with Sources/VoiceInput/SerialAudioRecorderLifecycle.swift.
// These deterministic concurrency tests never access a microphone or a service.
private final class Locked<Value> {
    private let lock = NSLock()
    private var value: Value
    init(_ value: Value) { self.value = value }
    func read() -> Value { lock.lock(); defer { lock.unlock() }; return value }
    func update(_ body: (inout Value) -> Void) { lock.lock(); defer { lock.unlock() }; body(&value) }
}

private enum TestError: Error { case assertion(String), startup }

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw TestError.assertion(message) }
}

private func wait(_ message: String, until condition: () -> Bool) throws {
    let deadline = Date().addingTimeInterval(2)
    while !condition() && Date() < deadline {
        RunLoop.current.run(until: Date().addingTimeInterval(0.001))
    }
    try expect(condition(), message)
}

private final class FakeBackend: AudioRecorderBackend {
    struct Status {
        var starts = 0
        var stops = 0
        var reuseRequests: [Bool] = []
        var touchedMainThread = false
        var onLevel: ((Double) -> Void)?
        var onPCMData: ((Data) -> Void)?
        var onFailure: ((Error) -> Void)?
    }
    let status = Locked(Status())
    let startGate: DispatchSemaphore?
    let stopGate: DispatchSemaphore?
    let fails: Bool
    let tail: [UInt8]
    let stopFailure: Error?
    let event: (String) -> Void

    init(startGate: DispatchSemaphore? = nil, stopGate: DispatchSemaphore? = nil,
         fails: Bool = false, tail: [UInt8] = [], stopFailure: Error? = nil, event: @escaping (String) -> Void = { _ in }) {
        self.startGate = startGate
        self.stopGate = stopGate
        self.fails = fails
        self.tail = tail
        self.stopFailure = stopFailure
        self.event = event
    }

    func start(isCurrent: @escaping () -> Bool, onLevel: @escaping (Double) -> Void,
               onPCMData: @escaping (Data) -> Void) throws {
        status.update {
            $0.starts += 1
            $0.touchedMainThread = $0.touchedMainThread || Thread.isMainThread
            $0.onLevel = onLevel
            $0.onPCMData = onPCMData
        }
        event("start")
        startGate?.wait()
        if fails {
            onPCMData(Data([9]))
            throw TestError.startup
        }
    }

    func stop() {
        stopGate?.wait()
        status.update {
            $0.stops += 1
            $0.touchedMainThread = $0.touchedMainThread || Thread.isMainThread
        }
        for byte in tail { status.read().onPCMData?(Data([byte])) }
        if let stopFailure { fail(stopFailure); fail(stopFailure) }
        event("stop")
    }

    func stop(reusingResources: Bool) {
        status.update { $0.reuseRequests.append(reusingResources) }
        stop()
    }

    func setFailureHandler(_ handler: @escaping (Error) -> Void) {
        status.update { $0.onFailure = handler }
    }

    func fail(_ error: Error = AudioRecorderStartupError.configurationChanged) {
        status.read().onFailure?(error)
    }

    // Deliberately retain callbacks after stop to simulate a late render callback.
    func emit(_ byte: UInt8) {
        let callbacks = status.read()
        callbacks.onLevel?(Double(byte))
        callbacks.onPCMData?(Data([byte]))
    }
}

@main private struct RecorderLifecycleTests {
    static func main() {
        let tests: [(String, () throws -> Void)] = [
            ("REC-001 slow startup keeps main queue responsive", delayedStartup),
            ("REC-002 cancellation during startup stops and suppresses callbacks", cancelStarting),
            ("REC-003 canceled queued startup never creates a backend", cancelQueued),
            ("REC-004 start-stop-start isolates sessions and serializes backends", rapidRestart),
            ("REC-005 startup failure cleans backend and reports once", failedStartup),
            ("REC-006 stop drains admitted PCM and waits for actual shutdown", stopDrain),
            ("REC-007 destruction cancels an in-flight startup", destruction),
            ("REC-008 engine return without PCM is not ready", waitsForPCM),
            ("REC-009 first level and PCM survive the starting gate", firstPacket),
            ("REC-010 empty PCM cannot announce readiness", emptyPCM),
            ("REC-011 first PCM timeout rebuilds once and rejects old callbacks", timeoutRecovery),
            ("REC-012 two empty attempts fail once and release both backends", timeoutFailure),
            ("REC-013 stopped engine during preparation rebuilds once", configurationRecovery),
            ("REC-014 running engine failure reports once without silent restart", runningFailure),
            ("REC-015 cancellation while waiting for PCM cancels retry", cancelWaitingForPCM),
            ("REC-016 PCM immediately followed by failure orders readiness then failure", readyThenFailure),
            ("REC-017 repeated conversion failure retries once and fails precisely", conversionFailure),
            ("REC-018 valid silent PCM is sufficient for readiness", silentPCM),
            ("REC-019 backend buffered tail is delivered before stop completion", bufferedTail),
            ("REC-020 a replacement session rejects the old backend tail and failure", replacedTail),
            ("REC-021 drain failure is reported once before stop completion", stopFailure),
            ("REC-022 only a ready first attempt can return stopped resources", reusableStop),
        ]
        var failures = 0
        let totalStart = Date()
        for (name, test) in tests {
            let start = Date()
            do {
                try test()
                print(String(format: "PASS %@ (%.3fs)", name, Date().timeIntervalSince(start)))
            } catch {
                failures += 1
                print("FAIL \(name): \(error)")
            }
        }
        print(String(format: "%d/%d passed, total %.3fs; fake backends only",
                     tests.count - failures, tests.count, Date().timeIntervalSince(totalStart)))
        exit(failures == 0 ? 0 : 1)
    }

    private static func delayedStartup() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); lifecycle.stop() }
        let backend = FakeBackend(startGate: gate)
        var completed = false
        var factoryOnMain = false
        let requestStart = Date()
        lifecycle.start(makeBackend: { factoryOnMain = Thread.isMainThread; return backend },
                        onLevel: { _ in }, onPCMData: { _ in }) { result in
            completed = Thread.isMainThread && (try? result.get()) != nil
        }
        try expect(Date().timeIntervalSince(requestStart) < 0.05, "start blocked caller")
        try wait("backend did not enter startup") { backend.status.read().starts == 1 }
        var mainRan = false
        DispatchQueue.main.async { mainRan = true }
        try wait("main queue stalled while backend startup was blocked") { mainRan }
        try expect(!completed, "startup completed before gate released")
        gate.signal()
        backend.emit(1)
        try wait("missing main-thread startup completion") { completed }
        var stopped = false
        lifecycle.stop { stopped = Thread.isMainThread }
        try wait("stop did not complete") { stopped }
        try expect(!factoryOnMain && !backend.status.read().touchedMainThread,
                   "backend construction/start/stop ran on main")
    }

    private static func cancelStarting() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); lifecycle.stop() }
        let backend = FakeBackend(startGate: gate)
        let callbacks = Locked(0)
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in callbacks.update { $0 += 1 } },
                        onPCMData: { _ in callbacks.update { $0 += 1 } }) { _ in callbacks.update { $0 += 1 } }
        try wait("backend did not enter startup") { backend.status.read().starts == 1 }
        backend.emit(1)
        var stopped = false
        let requestStart = Date()
        lifecycle.stop { stopped = Thread.isMainThread }
        try expect(Date().timeIntervalSince(requestStart) < 0.05, "stop blocked caller")
        backend.emit(2)
        gate.signal()
        try wait("canceled backend did not stop") { stopped }
        try expect(backend.status.read().stops == 1, "canceled startup was not cleaned exactly once")
        try expect(backend.status.read().reuseRequests == [false], "canceled startup offered resources for reuse")
        try expect(callbacks.read() == 0, "canceled startup leaked completion/level/PCM")
    }

    private static func cancelQueued() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); lifecycle.stop() }
        let first = FakeBackend(startGate: gate)
        lifecycle.start(makeBackend: { first }, onLevel: { _ in }, onPCMData: { _ in }, completion: { _ in })
        try wait("first startup did not block") { first.status.read().starts == 1 }
        let constructions = Locked(0)
        lifecycle.start(makeBackend: { constructions.update { $0 += 1 }; return FakeBackend() },
                        onLevel: { _ in }, onPCMData: { _ in }, completion: { _ in })
        var stopped = false
        lifecycle.stop { stopped = true }
        gate.signal()
        try wait("queue did not drain") { stopped }
        try expect(constructions.read() == 0, "canceled queued startup created a backend")
    }

    private static func rapidRestart() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); lifecycle.stop() }
        let events = Locked([String]())
        let old = FakeBackend(startGate: gate) { value in events.update { $0.append("old.\(value)") } }
        let new = FakeBackend { value in events.update { $0.append("new.\(value)") } }
        let oldCallbacks = Locked(0)
        let packets = Locked([UInt8]())
        var levels: [Double] = []
        var started = false
        lifecycle.start(makeBackend: { old }, onLevel: { _ in oldCallbacks.update { $0 += 1 } },
                        onPCMData: { _ in oldCallbacks.update { $0 += 1 } }) { _ in oldCallbacks.update { $0 += 1 } }
        try wait("old backend did not start") { old.status.read().starts == 1 }
        lifecycle.stop()
        lifecycle.start(makeBackend: { new }, onLevel: { levels.append($0) },
                        onPCMData: { data in packets.update { $0.append(contentsOf: data) } }) { _ in started = true }
        old.emit(1)
        gate.signal()
        try wait("new backend did not start") { new.status.read().starts == 1 }
        old.emit(2)
        new.emit(3)
        try wait("new callbacks were lost") { started && packets.read() == [3] && levels == [3] }
        try expect(oldCallbacks.read() == 0, "old callbacks crossed session boundary")
        try expect(events.read() == ["old.start", "old.stop", "new.start"], "backend operations overlapped or reordered")
    }

    private static func failedStartup() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let backend = FakeBackend(fails: true)
        let packets = Locked(0)
        var failures = 0
        var completionOnMain = false
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in },
                        onPCMData: { _ in packets.update { $0 += 1 } }) { result in
            completionOnMain = Thread.isMainThread
            if case .failure = result { failures += 1 }
        }
        try wait("failure was not delivered") { failures == 1 }
        var stopped = false
        lifecycle.stop { stopped = true }
        try wait("failed backend did not drain") { stopped }
        try expect(completionOnMain && backend.status.read().stops == 1, "failure cleanup/completion incorrect")
        try expect(backend.status.read().reuseRequests == [false], "failed startup offered resources for reuse")
        try expect(packets.read() == 0, "failed startup delivered PCM")
    }

    private static func stopDrain() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let packetGate = DispatchSemaphore(value: 0)
        let stopGate = DispatchSemaphore(value: 0)
        defer { packetGate.signal(); stopGate.signal(); lifecycle.stop() }
        let events = Locked([String]())
        let backend = FakeBackend(stopGate: stopGate) { value in events.update { $0.append(value) } }
        let packetEntered = Locked(false)
        var started = false
        var stopped = false
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { _ in
            packetEntered.update { $0 = true }
            packetGate.wait()
            events.update { $0.append("PCM") }
        }) { _ in started = true }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        try wait("first packet did not announce readiness") { started }
        try wait("PCM did not reach queue") { packetEntered.read() }
        lifecycle.stop {
            events.update { $0.append("completion") }
            stopped = Thread.isMainThread
        }
        var mainRan = false
        DispatchQueue.main.async { mainRan = true }
        try wait("main stalled while draining") { mainRan }
        try expect(!stopped && backend.status.read().stops == 0, "stop overtook admitted PCM")
        packetGate.signal()
        try wait("PCM did not finish") { events.read().contains("PCM") }
        try expect(!stopped, "stop completed before backend shutdown")
        stopGate.signal()
        try wait("stop completion missing") { stopped }
        try expect(events.read() == ["start", "PCM", "stop", "completion"], "stop drain order is incorrect")
    }

    private static func destruction() throws {
        var lifecycle: SerialAudioRecorderLifecycle? = SerialAudioRecorderLifecycle()
        weak let weakLifecycle = lifecycle
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal() }
        let backend = FakeBackend(startGate: gate)
        var completions = 0
        lifecycle?.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { _ in }) { _ in completions += 1 }
        try wait("backend did not enter startup") { backend.status.read().starts == 1 }
        lifecycle = nil
        try expect(weakLifecycle == nil, "queued startup retained lifecycle owner")
        gate.signal()
        try wait("destruction did not stop backend") { backend.status.read().stops == 1 }
        var mainDrained = false
        DispatchQueue.main.async { mainDrained = true }
        try wait("main queue did not drain") { mainDrained }
        try expect(completions == 0, "destroyed recorder delivered completion")
    }

    private static func waitsForPCM() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let backend = FakeBackend()
        var completed = false
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { _ in }) { _ in completed = true }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        try expect(!completed, "engine.start returning incorrectly announced ready with zero PCM")
        backend.emit(1)
        try wait("first PCM did not announce ready") { completed }
    }

    private static func firstPacket() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let gate = DispatchSemaphore(value: 0)
        defer { gate.signal(); lifecycle.stop() }
        let backend = FakeBackend(startGate: gate)
        var completed = false
        var levels: [Double] = []
        let packets = Locked([UInt8]())
        lifecycle.start(makeBackend: { backend }, onLevel: { value in
            if completed { levels.append(value) }
        }, onPCMData: { data in packets.update { $0.append(contentsOf: data) } }) { _ in completed = true }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(7)
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        gate.signal()
        try wait("first PCM and first level were not delivered after readiness") {
            completed && levels == [7] && packets.read() == [7]
        }
    }

    private static func emptyPCM() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let backend = FakeBackend()
        var completed = false
        let packets = Locked(0)
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in },
                        onPCMData: { _ in packets.update { $0 += 1 } }) { _ in completed = true }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.status.read().onPCMData?(Data())
        RunLoop.current.run(until: Date().addingTimeInterval(0.03))
        try expect(!completed && packets.read() == 0, "empty PCM incorrectly announced ready or escaped to ASR")
    }

    private static func timeoutRecovery() throws {
        let lifecycle = SerialAudioRecorderLifecycle(firstPCMTimeout: 0.05)
        defer { lifecycle.stop() }
        let old = FakeBackend()
        let fresh = FakeBackend()
        let constructions = Locked(0)
        let packets = Locked([UInt8]())
        var completions = 0
        var levels: [Double] = []
        lifecycle.start(makeBackend: {
            var index = 0
            constructions.update { $0 += 1; index = $0 }
            return index == 1 ? old : fresh
        }, onLevel: { levels.append($0) }, onPCMData: { data in packets.update { $0.append(contentsOf: data) } }) {
            if case .success = $0 { completions += 1 }
        }
        try wait("timeout did not construct a replacement") { fresh.status.read().starts == 1 }
        old.emit(8)
        old.fail()
        fresh.emit(3)
        try wait("replacement did not become ready") { completions == 1 && levels == [3] && packets.read() == [3] }
        try expect(constructions.read() == 2 && old.status.read().stops == 1, "retry did not fully release the old engine")
        var stopped = false
        lifecycle.stop { stopped = true }
        try wait("retry backend did not stop") { stopped }
        try expect(old.status.read().reuseRequests == [false] && fresh.status.read().reuseRequests == [false],
                   "a timeout or recovered attempt offered resources for reuse")
    }

    private static func timeoutFailure() throws {
        let lifecycle = SerialAudioRecorderLifecycle(firstPCMTimeout: 0.03)
        defer { lifecycle.stop() }
        let backends = Locked([FakeBackend]())
        let packets = Locked(0)
        var failures = 0
        var runtimeFailures = 0
        lifecycle.start(makeBackend: {
            let backend = FakeBackend()
            backends.update { $0.append(backend) }
            return backend
        }, onLevel: { _ in }, onPCMData: { _ in packets.update { $0 += 1 } },
                        onFailure: { _ in runtimeFailures += 1 }) { result in
            if case .failure(let error) = result, error as? AudioRecorderStartupError == .noPCM { failures += 1 }
        }
        try wait("zero PCM attempts did not fail") { failures == 1 }
        backends.read().forEach { $0.emit(9); $0.fail() }
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        try expect(backends.read().count == 2, "retry was unbounded")
        try expect(backends.read().allSatisfy { $0.status.read().stops == 1 }, "failed engines were not released exactly once")
        try expect(failures == 1 && runtimeFailures == 0 && packets.read() == 0, "failure leaked callbacks or duplicate reports")
    }

    private static func configurationRecovery() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let old = FakeBackend()
        let fresh = FakeBackend()
        let constructions = Locked(0)
        var ready = false
        lifecycle.start(makeBackend: {
            var index = 0
            constructions.update { $0 += 1; index = $0 }
            return index == 1 ? old : fresh
        }, onLevel: { _ in }, onPCMData: { _ in }) { if case .success = $0 { ready = true } }
        try wait("backend did not start") { old.status.read().starts == 1 }
        old.fail()
        try wait("configuration change did not rebuild") { fresh.status.read().starts == 1 }
        fresh.emit(2)
        try wait("rebuilt backend did not become ready") { ready }
        try expect(old.status.read().stops == 1 && constructions.read() == 2, "configuration recovery did not isolate engines")
    }

    private static func runningFailure() throws {
        let lifecycle = SerialAudioRecorderLifecycle(firstPCMTimeout: 0.03)
        defer { lifecycle.stop() }
        let backend = FakeBackend()
        let constructions = Locked(0)
        let packets = Locked([UInt8]())
        var completions = 0
        var failures = 0
        lifecycle.start(makeBackend: { constructions.update { $0 += 1 }; return backend },
                        onLevel: { _ in }, onPCMData: { data in packets.update { $0.append(contentsOf: data) } },
                        onFailure: { _ in failures += 1 }) { _ in completions += 1 }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        try wait("backend did not become ready") { completions == 1 }
        backend.fail()
        try wait("running failure was not delivered") { failures == 1 }
        backend.fail()
        backend.emit(9)
        RunLoop.current.run(until: Date().addingTimeInterval(0.06))
        try expect(constructions.read() == 1 && backend.status.read().stops == 1,
                   "running failure silently restarted or failed to release hardware")
        try expect(completions == 1 && failures == 1 && packets.read() == [1], "running failure duplicated completion or admitted late PCM")
        try expect(backend.status.read().reuseRequests == [false], "runtime failure offered resources for reuse")
    }

    private static func cancelWaitingForPCM() throws {
        let lifecycle = SerialAudioRecorderLifecycle(firstPCMTimeout: 0.03)
        let backend = FakeBackend()
        let constructions = Locked(0)
        var completions = 0
        lifecycle.start(makeBackend: { constructions.update { $0 += 1 }; return backend },
                        onLevel: { _ in }, onPCMData: { _ in }) { _ in completions += 1 }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        var stopped = false
        lifecycle.stop { stopped = true }
        try wait("waiting backend did not stop") { stopped }
        backend.emit(9)
        RunLoop.current.run(until: Date().addingTimeInterval(0.08))
        try expect(constructions.read() == 1 && completions == 0 && backend.status.read().stops == 1,
                   "cancelled readiness timeout retried or reported completion")
    }

    private static func readyThenFailure() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let backend = FakeBackend()
        var events: [String] = []
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { _ in backend.fail() },
                        onFailure: { _ in events.append("failure") }) { result in
            if case .success = result { events.append("ready") }
        }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        // Let both background events enqueue while the main queue is occupied.
        Thread.sleep(forTimeInterval: 0.03)
        try wait("immediate runtime failure lost the readiness transition") { events == ["ready", "failure"] }
    }

    private static func conversionFailure() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let backends = Locked([FakeBackend]())
        var failures = 0
        lifecycle.start(makeBackend: {
            let backend = FakeBackend()
            backends.update { $0.append(backend) }
            return backend
        }, onLevel: { _ in }, onPCMData: { _ in }) { result in
            if case .failure(let error) = result, error as? AudioRecorderStartupError == .conversionFailed { failures += 1 }
        }
        try wait("backend did not start") { backends.read().first?.status.read().starts == 1 }
        backends.read()[0].fail(AudioRecorderStartupError.conversionFailed)
        try wait("conversion failure did not rebuild") {
            backends.read().count == 2 && backends.read()[1].status.read().starts == 1
        }
        backends.read()[1].fail(AudioRecorderStartupError.conversionFailed)
        try wait("second conversion failure lost its reason") { failures == 1 }
        try expect(backends.read().count == 2 && backends.read().allSatisfy { $0.status.read().stops == 1 },
                   "conversion failure leaked an engine or retried more than once")
    }

    private static func silentPCM() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        defer { lifecycle.stop() }
        let backend = FakeBackend()
        var ready = false
        let packets = Locked(0)
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { data in
            if data == Data([0, 0]) { packets.update { $0 += 1 } }
        }) { if case .success = $0 { ready = true } }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.status.read().onPCMData?(Data([0, 0]))
        try wait("silence was confused with missing input") { ready && packets.read() == 1 }
    }
    private static func bufferedTail() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let backend = FakeBackend(tail: [2, 3])
        let packets = Locked([UInt8]())
        var ready = false
        var stopped = false
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in },
                        onPCMData: { data in packets.update { $0.append(contentsOf: data) } }) { _ in ready = true }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        try wait("backend did not become ready") { ready }
        lifecycle.stop {
            stopped = packets.read() == [1, 2, 3]
        }
        try wait("stop completion overtook or lost the captured tail") { stopped }
        backend.emit(4)
        RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        try expect(packets.read() == [1, 2, 3], "PCM after the drain barrier was admitted")
    }

    private static func replacedTail() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let stopGate = DispatchSemaphore(value: 0)
        defer { stopGate.signal(); lifecycle.stop() }
        let old = FakeBackend(stopGate: stopGate, tail: [8, 9], stopFailure: AudioRecorderStartupError.bufferOverflow)
        let fresh = FakeBackend()
        let oldPackets = Locked([UInt8]())
        let newPackets = Locked([UInt8]())
        var oldReady = false
        var oldFailures = 0
        var newReady = false
        lifecycle.start(makeBackend: { old }, onLevel: { _ in },
                        onPCMData: { data in oldPackets.update { $0.append(contentsOf: data) } },
                        onFailure: { _ in oldFailures += 1 }) { _ in oldReady = true }
        try wait("old backend did not start") { old.status.read().starts == 1 }
        old.emit(1)
        try wait("old backend did not become ready") { oldReady }
        lifecycle.stop()
        lifecycle.start(makeBackend: { fresh }, onLevel: { _ in },
                        onPCMData: { data in newPackets.update { $0.append(contentsOf: data) } }) { _ in newReady = true }
        stopGate.signal()
        try wait("new backend did not start") { fresh.status.read().starts == 1 }
        fresh.emit(2)
        try wait("new backend did not become ready") { newReady && newPackets.read() == [2] }
        try expect(oldPackets.read() == [1] && oldFailures == 0, "replaced capture submitted old buffered tail or failure")
    }

    private static func stopFailure() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let backend = FakeBackend(tail: [2], stopFailure: AudioRecorderStartupError.bufferOverflow)
        var ready = false
        var events: [String] = []
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in }, onPCMData: { _ in },
                        onFailure: { error in
            if error as? AudioRecorderStartupError == .bufferOverflow { events.append("failure") }
        }) { if case .success = $0 { ready = true } }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        try wait("backend did not become ready") { ready }
        lifecycle.stop { events.append("completion") }
        try wait("drain did not complete") { events.contains("completion") }
        try expect(events == ["failure", "completion"], "drain failure was lost, duplicated, or arrived after success barrier")
    }

    private static func reusableStop() throws {
        let lifecycle = SerialAudioRecorderLifecycle()
        let backend = FakeBackend(tail: [2, 3])
        let packets = Locked([UInt8]())
        var ready = false
        var stopped = false
        lifecycle.start(makeBackend: { backend }, onLevel: { _ in },
                        onPCMData: { data in packets.update { $0.append(contentsOf: data) } }) {
            if case .success = $0 { ready = true }
        }
        try wait("backend did not start") { backend.status.read().starts == 1 }
        backend.emit(1)
        try wait("backend did not become ready") { ready }
        lifecycle.stop { stopped = true }
        try wait("normal stop did not finish") { stopped }
        try expect(backend.status.read().reuseRequests == [true], "normal ready stop did not permit resource reuse")
        try expect(packets.read() == [1, 2, 3], "resource reuse permission changed tail delivery")
    }

}
