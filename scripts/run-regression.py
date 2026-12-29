#!/usr/bin/env python3
"""Run the background-safe regression suite and retain each result, including failures."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


class RegressionRun:
    def __init__(self, output):
        self.output = output.resolve()
        self.output.mkdir(parents=True, exist_ok=True)
        self.results = []

    def check(self, name, command, cwd=ROOT):
        started = time.monotonic()
        with (self.output / f"{name}.log").open("w") as log:
            try:
                result = subprocess.run(command, cwd=cwd, stdout=log, stderr=subprocess.STDOUT, timeout=600)
                code = result.returncode
            except subprocess.TimeoutExpired:
                code = 124
                log.write("\nTimed out after 600 seconds.\n")
            except OSError as error:
                code = 127
                log.write(f"\nCould not start command: {error}\n")
        record = {"name": name, "command": list(map(str, command)), "cwd": str(cwd),
                  "exit": code, "seconds": round(time.monotonic() - started, 3)}
        self.results.append(record)
        (self.output / "checks.json").write_text(json.dumps(self.results, ensure_ascii=False, indent=2) + "\n")
        print(f"{'PASS' if code == 0 else 'FAIL'} {name}: {record['seconds']}s", flush=True)
        return code == 0

    def compile_and_run(self, name, sources, directory, linked_core=False):
        binary = directory / name
        command = ["swiftc", "-parse-as-library", "-swift-version", "5", "-target", "arm64-apple-macosx14.0"]
        if linked_core:
            build = ROOT / "mac-app/.build/arm64-apple-macosx/release"
            command += ["-I", str(build / "Modules")]
            command += sorted(map(str, (build / "VoiceInputCore.build").glob("*.swift.o")))
        command += [str(ROOT / source) for source in sources] + ["-o", str(binary)]
        if self.check(name + "-compile", command):
            self.check(name, [str(binary)])


def parse_arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--live-config", type=Path, help="Opt in to one existing ASR + LLM fixture request; credentials are never printed.")
    parser.add_argument("--live-env", type=Path, help="Also run the existing ASR and rewrite fixture matrix using this local environment file.")
    args = parser.parse_args()
    if args.live_env and not args.live_config:
        parser.error("--live-env requires --live-config")
    return args


def run_live_regressions(run, args):
    if args.live_config:
        run.check("live-models", ["zsh", "mac-app/scripts/test-model-usage-clients.sh", "--live", "--config", str(args.live_config.resolve())])
    if not args.live_env:
        return
    run.check("integration-tools-build", ["swift", "build", "--package-path", "mac-app", "-c", "release"])
    build = ROOT / "mac-app/.build/arm64-apple-macosx/release"
    run.check("live-asr-streaming", [str(build / "VoiceInputDoubaoASRIntegrationTests"), "--config", str(args.live_config.resolve())])
    command = [str(build / "VoiceInputRewriteIntegrationTests"), "--config", str(args.live_config.resolve()),
               "--env", str(args.live_env.resolve()), "--expected-model", "doubao-seed-2-0-mini-260428"]
    for name, flags in [("live-rewrite", []), ("live-formatting", ["--formatting-cases"]),
                        ("live-custom-prompt", ["--settings-prompt-case"]),
                        ("live-configuration-transfer", ["--settings-config-transfer-case"])]:
        run.check(name, command + flags)


def main():
    args = parse_arguments()
    run = RegressionRun(args.output)
    run.check("core", ["swift", "run", "--package-path", "mac-app", "-c", "release", "VoiceInputCoreTests"])
    run.check("app-build", ["swift", "build", "--package-path", "mac-app", "-c", "release", "--product", "VoiceInput"])
    for name in ["signing-policy", "recorder-sink", "function-key", "microphone-routing",
                 "microphone-settings", "microphone-devices", "model-usage-clients",
                 "recorder-motion", "rewrite-motion", "concise-settings"]:
        run.check(name, ["zsh", f"mac-app/scripts/test-{name}.sh"])
    for name in ["asr-startup-diagnostics", "doubao-immediate-send"]:
        run.check(name, ["bash", f"scripts/test-{name}.sh"])
    for name in ["input-cancellation", "feedback-input-order", "waveform-live-response"]:
        run.check(name + "-source-contract", ["python3", f"mac-app/scripts/check-{name}.py"])
    with tempfile.TemporaryDirectory(prefix="voiceinput-regression-") as temporary:
        directory = Path(temporary)
        for name, files, core in [
            ("window-size", ["VoiceInput/WorkbenchLayout.swift", "VoiceInput/MainWindowSizeMigration.swift"], False),
            ("configuration-clipboard", ["VoiceInput/ModelConfigurationClipboard.swift"], False),
            ("recording-audio-delivery", ["VoiceInput/RecordingAudioDeliveryGate.swift"], False),
            ("waveform-display-cadence", [str(file.relative_to(ROOT / "mac-app/Sources"))
                                         for file in sorted((ROOT / "mac-app/Sources/VoiceInputCore").glob("*.swift"))], False),
            ("input-cancellation", ["VoiceInput/CrossApplicationTextInputClient.swift"], True),
        ]:
            script_name = "main-window-size" if name == "window-size" else name
            run.compile_and_run(name, [f"mac-app/Sources/{file}" for file in files]
                                + [f"mac-app/scripts/test-{script_name}.swift"], directory, linked_core=core)
    for task in ["build", "test"]:
        run.check("web-" + task, ["npm", "run", task], cwd=ROOT / "prototype")
    run_live_regressions(run, args)
    pending = ["Native installed UI navigation/version/save/reopen", "Physical Fn and microphone capture",
               "Cross-app text insertion", "Audible completion-sound playback",
               "Other providers, mixed-language/lightweight fixtures and sustained live latency"]
    (run.output / "pending.json").write_text(json.dumps(pending, indent=2) + "\n")
    failures = sum(item["exit"] != 0 for item in run.results)
    print(f"{len(run.results) - failures}/{len(run.results)} commands passed; native UI/hardware acceptance is separate.")
    return int(failures != 0)


if __name__ == "__main__":
    raise SystemExit(main())
