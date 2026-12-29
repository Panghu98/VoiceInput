import Foundation
import VoiceInputCore

// Reentrant waiting is injected; these tests never query AX, activate a window,
// touch the real clipboard or post keyboard events.
@main private struct InputCancellationTests {
    enum Failure: Error { case assertion(String) }
    static var passed = 0
    static func expect(_ label: String, _ check: @autoclosure () -> Bool) throws {
        guard check() else { throw Failure.assertion(label) }
        passed += 1
        print("PASS INPUT-CANCEL-\(passed) \(label)")
    }
    static func main() {
        do {
            let client = CrossApplicationTextInputClient()
            var checks = 0
            let invalid = client.insert("fixed non-sensitive fixture", into: nil) { checks += 1; return false }
            try expect("already-invalid insertion stops before all OS access", invalid == .notInserted && checks == 1)
            checks = 0
            let empty = client.insert("", into: nil) { checks += 1; return true }
            try expect("empty insertion does not inspect OS state", empty == .notInserted && checks == 0)

            var targetQueries = 0
            var waitCalls = 0
            let invalidWait = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 1, isStillValid: { false },
                isTargetConfirmed: { targetQueries += 1; return true },
                runUntil: { _ in waitCalls += 1 })
            try expect("cancelled activation never checks or waits for a target", !invalidWait && targetQueries == 0 && waitCalls == 0)

            var valid = true
            var targetReady = false
            targetQueries = 0
            waitCalls = 0
            let cancelledWhileWaiting = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 1, isStillValid: { valid },
                isTargetConfirmed: { targetQueries += 1; return targetReady },
                runUntil: { _ in waitCalls += 1; valid = false; targetReady = true })
            try expect("Escape during activation wins over a newly ready target",
                       !cancelledWhileWaiting && targetQueries == 1 && waitCalls == 1)

            var currentSession = 7
            let capturedSession = currentSession
            waitCalls = 0
            let superseded = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 1, isStillValid: { currentSession == capturedSession },
                isTargetConfirmed: { currentSession != capturedSession },
                runUntil: { _ in waitCalls += 1; currentSession = 8 })
            try expect("new session prevents old insertion resuming", !superseded && waitCalls == 1)

            waitCalls = 0
            let confirmed = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 1, isStillValid: { true }, isTargetConfirmed: { true },
                runUntil: { _ in waitCalls += 1 })
            try expect("valid confirmed target returns without waiting", confirmed && waitCalls == 0)

            valid = true
            let invalidatedByCheck = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 1, isStillValid: { valid },
                isTargetConfirmed: { valid = false; return true },
                runUntil: { _ in waitCalls += 1 })
            try expect("target check cannot resurrect an invalidated session", !invalidatedByCheck)

            targetQueries = 0
            let expiredAndCancelled = CrossApplicationTextInputClient.waitForTargetActivation(
                timeout: 0, isStillValid: { false },
                isTargetConfirmed: { targetQueries += 1; return true }, runUntil: { _ in })
            try expect("deadline exit also checks cancellation before target", !expiredAndCancelled && targetQueries == 0)
            print("\(passed)/\(passed) passed; injected wait / early invalidation only, no real UI or input acceptance.")
        } catch { print("FAIL \(error)"); exit(1) }
    }
}
