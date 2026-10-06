import Foundation

// Appended to SpeechPipelineClients.swift by the companion script so this test can
// exercise private queue transitions without opening a WebSocket or microphone.
private extension RealtimeASRClient {
    static func testStartupDiagnostics(in directory: URL) throws {
        struct Failure: Error { let message: String }
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
            if !condition() { throw Failure(message: message) }
        }
        func fixture(_ name: String) -> (RealtimeASRClient, URL) {
            let file = directory.appendingPathComponent(name + ".log")
            return (RealtimeASRClient(diagnosticLog: DiagnosticLog(fileURL: file)), file)
        }
        func contents(_ file: URL) -> String {
            (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        }
        func count(_ event: String, in log: String) -> Int {
            log.components(separatedBy: " asr " + event + " ").count - 1
        }

        let (appending, appendLog) = fixture("append")
        appending.append(Data())
        appending.append(Data([1, 2, 3, 4]))
        appending.append(Data([5, 6]))
        appending.stateQueue.sync {}
        let firstAppend = contents(appendLog)
        try expect(count("audio.first_appended", in: firstAppend) == 1, "append must log once")
        try expect(firstAppend.contains("bytes=4") && firstAppend.contains("duration_ms="), "append needs size and time")
        try expect(firstAppend.contains("session_id=" + appending.diagnosticSessionID), "append must share ASR session ID")
        try expect(!firstAppend.contains("audio.first_send_completed"), "buffered input is not a send")
        appending.stateQueue.sync { appending.finishLocked(.failure(CancellationError())) }
        let cancelled = contents(appendLog)
        try expect(cancelled.contains("chunks_appended=2") && cancelled.contains("bytes_appended=6"), "cancel must preserve append totals")
        print("PASS ASR-DIAG-001 first append and cancellation totals")

        let (tagged, tagLog) = fixture("message-kinds")
        try tagged.stateQueue.sync {
            tagged.enqueueLocked(text: try QwenRealtimeASRMessageBuilder.sessionUpdate())
            tagged.enqueueQwenActionsLocked([.audio(Data([1, 2])), .commit, .finish])
            tagged.enqueueLocked(data: try DoubaoASRFrameBuilder.initialRequest())
            tagged.enqueueDoubaoActionsLocked([.audio(Data([3, 4]), isFinal: false), .audio(Data(), isFinal: true)])
            let kinds = tagged.pendingMessages.map { queued -> String in
                switch queued.kind {
                case .control: return "control"
                case .audio(let bytes): return "pcm-\(bytes)"
                }
            }
            try expect(kinds == ["control", "pcm-2", "control", "control", "control", "pcm-2", "pcm-0"], "both providers must distinguish controls and PCM")
        }
        try expect(!contents(tagLog).contains("audio.first_send_completed"), "enqueue does not mean send completed")
        try expect(contents(tagLog).contains("count_scope=client_append"), "legacy sent aliases need an explicit count scope")
        print("PASS ASR-DIAG-002 control and audio queue tags")

        let (sending, sendLog) = fixture("send")
        sending.stateQueue.sync {
            let completion = sending.startedAt.advanced(by: .milliseconds(20))
            sending.handleSendCompletionLocked(nil, kind: .control, completedAt: completion)
            sending.handleSendCompletionLocked(nil, kind: .audio(bytes: 0), completedAt: completion)
        }
        try expect(!contents(sendLog).contains("audio.first_send_completed"), "controls and empty terminal packets are not first audio")
        sending.stateQueue.sync {
            let completion = sending.startedAt.advanced(by: .milliseconds(25))
            sending.handleSendCompletionLocked(nil, kind: .audio(bytes: 3200), completedAt: completion)
            sending.handleSendCompletionLocked(nil, kind: .audio(bytes: 6400), completedAt: completion)
        }
        let sent = contents(sendLog)
        try expect(count("audio.first_send_completed", in: sent) == 1, "successful audio send must log once")
        try expect(sent.contains("bytes=3200") && sent.contains("duration_ms=25"), "send must measure the callback time")
        try expect(sent.contains("completion_scope=urlsession_send_callback"), "send must not imply server receipt")
        try expect(sent.contains("session_id=" + sending.diagnosticSessionID), "send must share ASR session ID")
        print("PASS ASR-DIAG-003 first successful nonempty audio send")

        let (initiating, initiateLog) = fixture("send-started")
        initiating.stateQueue.sync {
            let at = initiating.startedAt.advanced(by: .milliseconds(12))
            initiating.recordSendStartedLocked(kind: .control, at: at)
            initiating.recordSendStartedLocked(kind: .audio(bytes: 0), at: at)
        }
        try expect(!contents(initiateLog).contains("audio.first_send_started"), "controls and empty terminal do not start PCM send")
        initiating.stateQueue.sync {
            let at = initiating.startedAt.advanced(by: .milliseconds(15))
            initiating.recordSendStartedLocked(kind: .audio(bytes: 320), at: at)
            initiating.recordSendStartedLocked(kind: .audio(bytes: 640), at: at)
        }
        let initiated = contents(initiateLog)
        try expect(count("audio.first_send_started", in: initiated) == 1 && initiated.contains("duration_ms=15") && initiated.contains("bytes=320"), "first send call logged once at invocation")
        try expect(initiated.contains("send_scope=urlsession_send_call") && !initiated.contains("audio.first_send_completed"), "send call is distinct from send completion")
        print("PASS ASR-DIAG-006 first send invocation time")

        let (failed, failureLog) = fixture("failed-send")
        failed.stateQueue.sync {
            failed.handleSendCompletionLocked(URLError(.timedOut), kind: .audio(bytes: 3200), completedAt: .now)
            failed.handleSendCompletionLocked(nil, kind: .audio(bytes: 3200), completedAt: .now)
        }
        let failure = contents(failureLog)
        try expect(count("audio.first_send_completed", in: failure) == 0, "failed or closed sends must not log success")
        try expect(failure.contains("chunks_appended=0") && failure.contains("bytes_appended=0"), "zero-PCM failure must report zero totals")
        print("PASS ASR-DIAG-004 failed sends and zero-PCM termination")

        let (transcribing, transcriptLog) = fixture("transcript")
        transcribing.stateQueue.sync {
            transcribing.publishTranscriptLocked(" \n", completed: false)
            transcribing.publishTranscriptLocked("diagnostic-canary", completed: false)
            transcribing.publishTranscriptLocked("another-canary", completed: true)
            transcribing.finishLocked(.success("final-canary"))
        }
        let transcribed = contents(transcriptLog)
        try expect(count("transcript.first_nonempty", in: transcribed) == 1, "first nonempty transcript must log once")
        try expect(transcribed.contains("characters=17") && transcribed.contains("duration_ms="), "transcript diagnostics need count and time")
        try expect(!transcribed.contains("canary"), "diagnostics must never include transcript content")
        try expect(transcribed.contains("session_id=" + transcribing.diagnosticSessionID), "transcript must share ASR session ID")
        try expect(transcribed.contains("session.succeeded bytes_appended=0 chunks_appended=0"), "success must report append totals")
        print("PASS ASR-DIAG-005 nonempty transcript and content privacy")
    }
}

@main private struct ASRStartupDiagnosticsTests {
    static func main() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("VoiceInput-ASR-diagnostics-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try RealtimeASRClient.testStartupDiagnostics(in: directory)
        print("ASR startup diagnostic checks: 6/6 passed; no microphone or service used")
    }
}
