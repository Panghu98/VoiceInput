#!/bin/zsh
# Run at the repository root. The first argument must be an empty scratch directory.
set -euo pipefail
probe_dir=${0:A:h}
q=${1:?Pass an empty temporary directory}
source_root=${2:-"$PWD"}
b="$PWD/mac-app/.build/arm64-apple-macosx/release"
s="$q/src"
mkdir "$s" "$q/home"
cp "$source_root"/mac-app/Sources/VoiceInput/*.swift "$s/"
python3 - "$s" <<'PY'
import sys
from pathlib import Path
src=Path(sys.argv[1])
for key,field in [('HomeView','home'),('RecorderPanel','panel'),('LiveWaveform','waveform')]:
 p=src/(key+'.swift')
 s=p.read_text()
 marker='struct '+key+': View {'
 i=s.index('var body: some View {',s.index(marker))+len('var body: some View {')
 p.write_text(s[:i]+'\n        let _ = Counts.'+field+' += 1'+s[i:])
p=src/'ApplicationModel.swift'
s=p.read_text()
monitor='            synchronizeRecordingEscapeMonitor()'
assert monitor in s
s=s.replace(monitor, '            // No keyboard monitor in this isolated harness')
s+="""
extension ApplicationModel {
    func benchBegin() { recorderState = .recording }
    func benchLevel(_ level: Double) { appendAudioLevel(level) }
    func benchProcessing() { resetWaveform(); beginProcessingFeedback() }
    func benchDone() { processingFeedback = .completedRewrite; recorderFeedbackStartedAt = .now; recorderState = .completed; scheduleFeedbackDismissal(for: .completed) }
    func benchFinish() -> Int64 { finishProcessingMeasurement() }
}
"""
p.write_text(s)
PY
sources=("$s"/*.swift)
sources=("${(@)sources:#*/VoiceInputApp.swift}")
swiftc -parse-as-library -O -swift-version 5 -target arm64-apple-macosx14.0 -j 6 \
 -I "$b/Modules" -Xcc -fmodule-map-file="$b/VoiceInputAudioRing.build/module.modulemap" \
 -I mac-app/Sources/VoiceInputAudioRing/include "${sources[@]}" "$probe_dir/measure.swift" \
 "$b"/VoiceInputCore.build/*.swift.o "$b"/VoiceInputAudioRing.build/*.o -o "$q/check"
CFFIXED_USER_HOME="$q/home" "$q/check"
