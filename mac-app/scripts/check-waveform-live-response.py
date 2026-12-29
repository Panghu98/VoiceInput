#!/usr/bin/env python3
"""Wiring guard only; cannot prove microphone onset or real animation quality."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
model = (root / 'Sources/VoiceInput/ApplicationModel.swift').read_text()
level = model.split('private func appendAudioLevel(', 1)[1].split('private func resetWaveform(', 1)[0]
startup = model.split('private func startAudioSession(', 1)[1].split('private func handleRecordingFailure(', 1)[0]
assert 'waveform.append(level, at:' in level
assert startup.index('recorder.start(') < startup.index('try client.start(configuration: configuration)')
assert 'onPCMData: { [weak deliveryGate] data in deliveryGate?.append(data) }' in startup
assert 'self.recordingAudioDeliveryGate?.allowDelivery()' in model
view = (root / 'Sources/VoiceInput/LiveWaveform.swift').read_text()
panel = (root / 'Sources/VoiceInput/RecorderPanel.swift').read_text()
assert 'waveform: model.waveform' in panel
assert 'let waveform = RecorderWaveform()' in model
assert '@ObservedObject var waveform: RecorderWaveform' in view
assert view.index('currentLevel = live') < view.index('cadence.sample(')
assert 'CATransaction.setDisableActions(true)' in view and 'if index < 15' in view
print('LIVE-ORDER passed: live level precedes history cadence; capture is enqueued before network setup; PCM bypasses display pacing. Static wiring only.')
