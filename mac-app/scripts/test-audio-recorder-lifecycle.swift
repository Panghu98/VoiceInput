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
        var touchedMainThread = false
        var onLevel: ((Double) -> Void)?
        var onPCMData: ((Data) -> Void)?
    }
    let status = Locked(Status())
    let startGate: DispatchSemaphore?
    let stopGate: DispatchSemaphore?
    let fails: Bool
    let event: (String) -> Void

    init(startGate: DispatchSemaphore? = nil, stopGate: DispatchSemaphore? = nil,
         fails: Bool = false, event: @escaping (String) -> Void = { _ in }) {
        self.startGate = startGate
        self.stopGate = stopGate
        self.fails = fails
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
        event("stop")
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
        try wait("new backend did not start") { started }
        old.emit(2)
        new.emit(3)
        try wait("new callbacks were lost") { packets.read() == [3] && levels == [3] }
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
        try wait("backend did not start") { started }
        backend.emit(1)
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
}
