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
        print("4/4 passed; state-only tests, no device or notification access")
    }
}
