#!/usr/bin/env python3
"""Wiring guard only; cannot prove microphone onset or real animation quality."""
from pathlib import Path

root = Path(__file__).resolve().parents[1]
model = (root / 'Sources/VoiceInput/ApplicationModel.swift').read_text()
level = model.split('private func appendAudioLevel(', 1)[1].split('private func resetWaveform(', 1)[0]
startup = model.split('private func startAudioSession(', 1)[1].split('private func handleRecordingFailure(', 1)[0]
assert level.index('audioLevel = level') < level.index('waveformDisplayCadence.sample(')
assert startup.index('recorder.start(') < startup.index('try client.start(configuration: configuration)')
assert 'onPCMData: { [weak deliveryGate] data in deliveryGate?.append(data) }' in startup
assert 'self.recordingAudioDeliveryGate?.allowDelivery()' in model
view = (root / 'Sources/VoiceInput/LiveWaveform.swift').read_text()
panel = (root / 'Sources/VoiceInput/RecorderPanel.swift').read_text()
assert 'currentLevel: model.audioLevel' in panel
assert 'currentLevel' in view and '.transaction' in view and 'disablesAnimations = true' in view
print('LIVE-ORDER passed: live level precedes history cadence; capture is enqueued before network setup; PCM bypasses display pacing. Static wiring only.')
