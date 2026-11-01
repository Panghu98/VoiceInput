#!/usr/bin/env python3
"""Static architecture guard; does not replace a real target-input integration test."""
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
source = (root / 'Sources/VoiceInput/ApplicationModel.swift').read_text()

def method(name):
    start = source.index('func ' + name + '(')
    body = source.index('{', start)
    depth = 1
    end = body + 1
    while depth:
        depth += (source[end] == '{') - (source[end] == '}')
        end += 1
    return source[body:end]

completion = method('completeRecording')
presentation = method('recorderFeedbackDidAppear')
dismissal = method('scheduleFeedbackDismissal')
write = completion.index('textInputClient.insert(')
written_guard = completion.index('guard insertionOutcome.didWriteIntoTarget')
# Manual paste has its own earlier .completed state. Check actual input success.
feedback = completion.index('recorderState = .completed', written_guard)
assert write < feedback, 'Text must be delivered before successful feedback is published'
assert write < written_guard < feedback
manual = completion[completion.index('if recordingUsesManualPaste && insertionOutcome == .copiedToClipboard'):written_guard]
assert 'processingFeedback = .manualPaste' in manual and 'return' in manual
assert not re.search(r'\bawait\b|Task\.sleep|Thread\.sleep|asyncAfter', completion), 'Input completion must not wait for presentation'
assert completion.index('recorderFeedbackStartedAt = .now', written_guard) < feedback < completion.index('scheduleFeedbackDismissal', written_guard), 'The model starts the deadline when successful feedback is published'
assert 'textInputClient.insert(' not in presentation + dismissal, 'UI callbacks must not own delivery'
assert 'scheduleFeedbackDismissal' not in presentation, 'Repeated presentation must not restart the timer'
assert 'Task.sleep(until: startedAt.advanced(by: RecorderFeedbackTiming.totalDuration)' in dismissal
assert 'catch' in dismissal and 'recorderState == state' in dismissal and 'recorderFeedbackStartedAt == startedAt' in dismissal
assert 'recorderFeedbackStartedAt = nil' not in dismissal, 'The retained capsule must keep its expired frame while the window hides'
assert 'completionFeedbackTask?.cancel()' in method('resetProcessingFeedback')
assert 'resetProcessingFeedback()' in method('beginRecording')
assert '.processing' in method('handleEscape') and '.processing' in method('synchronizeRecordingEscapeMonitor')
assert 'recordingSessionID = nil' in method('cancelRecording')
assert 'recordingSessionID == sessionID' in method('finishStoppedRecording')
print('STATIC-01 通过：先写入再反馈，呈现/隐藏不负责写入，计时可取消。仅为静态架构检查。')
