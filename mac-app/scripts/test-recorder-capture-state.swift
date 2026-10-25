import Foundation

@main private struct CaptureStateTests {
    static func main() {
        let beforeSetup = RecorderCaptureState()
        precondition(!beforeSetup.recordConfigurationChange())
        do { try beforeSetup.checkConfiguration(); fatalError("obsolete hardware format accepted") }
        catch { precondition(error as? AudioRecorderStartupError == .configurationChanged) }
        print("PASS CONFIG-001 configuration change before graph setup requires rebuild")

        let duringStart = RecorderCaptureState()
        try! duringStart.checkConfiguration()
        precondition(!duringStart.recordConfigurationChange())
        do { try duringStart.markStarted(); fatalError("change during engine.start was forgotten") }
        catch { precondition(error as? AudioRecorderStartupError == .configurationChanged) }
        print("PASS CONFIG-002 configuration change during start cannot announce ready")

        let started = RecorderCaptureState()
        try! started.markStarted()
        precondition(started.recordConfigurationChange())
        precondition(started.claimFailure() && !started.claimFailure())
        print("PASS CONFIG-003 configuration change after start claims one failure")

        let retry = RecorderCaptureState()
        try! retry.checkConfiguration()
        try! retry.markStarted()
        print("PASS CONFIG-004 a new backend has independent configuration state")
        var events: [(String, [String: String])] = []
        let signal = RecorderCaptureState(onDiagnostic: { events.append(($0, $1)) })
        for rms: Float in [0, 0.0009, 0.001, -.infinity, .infinity, .nan] {
            signal.recordSignal(rms: rms)
        }
        precondition(events.isEmpty, "silence, threshold equality or nonfinite values claimed signal")
        signal.recordSignal(rms: 0.00101)
        precondition(events.count == 1 && events[0].0 == "capture.first_signal")
        precondition(Set(events[0].1.keys) == ["elapsed_ms"], "signal diagnostic disclosed sample or signal values")
        precondition(UInt64(events[0].1["elapsed_ms"]!) != nil)
        print("PASS SIGNAL-001 only finite RMS above -60dBFS emits a metadata-only signal event")

        signal.recordSignal(rms: 0.5)
        signal.recordSignal(rms: 0)
        signal.recordSignal(rms: 0.1)
        precondition(events.count == 1, "signal rearmed after silence in the same capture attempt")
        print("PASS SIGNAL-002 repeated threshold crossings emit once per capture attempt")

        var attempts = 0
        let first = RecorderCaptureState(onDiagnostic: { _, _ in attempts += 1 })
        let replacement = RecorderCaptureState(onDiagnostic: { _, _ in attempts += 1 })
        first.recordSignal(rms: 0.05)
        replacement.recordSignal(rms: 0.001)
        precondition(attempts == 1)
        replacement.recordSignal(rms: 0.05)
        precondition(attempts == 2, "a fresh backend attempt failed to reset the threshold latch")
        print("PASS SIGNAL-003 a fresh backend attempt independently resets the threshold latch")

        let resultLock = NSLock()
        var winners = 0
        let raceState = RecorderCaptureState(onDiagnostic: { _, _ in
            resultLock.lock(); winners += 1; resultLock.unlock()
        })
        DispatchQueue.concurrentPerform(iterations: 100) { _ in
            raceState.recordSignal(rms: 0.01)
        }
        precondition(winners == 1)
        print("PASS SIGNAL-004 concurrent observations in one attempt emit exactly once")
        let reusable = RecorderCaptureState()
        precondition(!reusable.canReuseStoppedEngine, "unstarted engine became reusable")
        try! reusable.markStarted()
        precondition(reusable.canReuseStoppedEngine)
        precondition(reusable.claimFailure())
        precondition(!reusable.canReuseStoppedEngine, "failure discovered during drain did not revoke reuse")
        print("PASS REUSE-001 a drain failure revokes a started capture's reuse eligibility")

        let changed = RecorderCaptureState()
        try! changed.markStarted()
        precondition(changed.canReuseStoppedEngine)
        changed.recordConfigurationChange()
        precondition(!changed.canReuseStoppedEngine, "configuration change did not revoke reuse")
        print("PASS REUSE-002 configuration changes revoke reuse without needing a failure callback")
        print("10/10 passed; state-only tests, no device or notification access")
    }
}
