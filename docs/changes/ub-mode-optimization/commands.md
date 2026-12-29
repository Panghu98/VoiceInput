# 本轮最终回归命令

以下由 evidence/regression-final/checks.json 生成。路径参数不含密钥或正文。

### core

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 2.657 秒。

### app-build

```sh
swift build --package-path mac-app -c release --product VoiceInput
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.509 秒。

### signing-policy

```sh
zsh mac-app/scripts/test-signing-policy.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.077 秒。

### recorder-sink

```sh
zsh mac-app/scripts/test-recorder-sink.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 6.394 秒。

### function-key

```sh
zsh mac-app/scripts/test-function-key.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.945 秒。

### microphone-routing

```sh
zsh mac-app/scripts/test-microphone-routing.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.633 秒。

### microphone-settings

```sh
zsh mac-app/scripts/test-microphone-settings.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 4.458 秒。

### microphone-devices

```sh
zsh mac-app/scripts/test-microphone-devices.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.482 秒。

### model-usage-clients

```sh
zsh mac-app/scripts/test-model-usage-clients.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.488 秒。

### recorder-motion

```sh
zsh mac-app/scripts/test-recorder-motion.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 4.564 秒。

### rewrite-motion

```sh
zsh mac-app/scripts/test-rewrite-motion.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 5.055 秒。

### concise-settings

```sh
zsh mac-app/scripts/test-concise-settings.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.040 秒。

### asr-startup-diagnostics

```sh
bash scripts/test-asr-startup-diagnostics.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 5.799 秒。

### doubao-immediate-send

```sh
bash scripts/test-doubao-immediate-send.sh
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.075 秒。

### input-cancellation-source-contract

```sh
python3 mac-app/scripts/check-input-cancellation.py
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.041 秒。

### feedback-input-order-source-contract

```sh
python3 mac-app/scripts/check-feedback-input-order.py
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.037 秒。

### waveform-live-response-source-contract

```sh
python3 mac-app/scripts/check-waveform-live-response.py
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.039 秒。

### window-size-compile

```sh
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInput/WorkbenchLayout.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInput/MainWindowSizeMigration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/scripts/test-main-window-size.swift -o /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/window-size
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.772 秒。

### window-size

```sh
/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/window-size
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.441 秒。

### configuration-clipboard-compile

```sh
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInput/ModelConfigurationClipboard.swift /Users/panghu/work/voice-input-ub-mode/mac-app/scripts/test-configuration-clipboard.swift -o /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/configuration-clipboard
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.612 秒。

### configuration-clipboard

```sh
/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/configuration-clipboard
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.289 秒。

### recording-audio-delivery-compile

```sh
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInput/RecordingAudioDeliveryGate.swift /Users/panghu/work/voice-input-ub-mode/mac-app/scripts/test-recording-audio-delivery.swift -o /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/recording-audio-delivery
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.505 秒。

### recording-audio-delivery

```sh
/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/recording-audio-delivery
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.345 秒。

### waveform-display-cadence-compile

```sh
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ASRModelSwitchPolicy.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/AccessibilityPermissionRestart.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ApplicationVersion.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/CompletionSoundGate.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/CompletionTextInputTargetPolicy.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/CrossApplicationTextInsertion.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/CrossApplicationTextInsertionPlan.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/CrossApplicationTextTargetGate.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/DailyCharacterStatistics.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/DiagnosticLog.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/DoubaoRealtimeASRProtocol.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/FunctionKeyEdgeState.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/InputCompletionNavigationPolicy.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/InputHistory.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/LocalModelConfiguration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/MicrophoneRecoveryPolicy.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/MicrophoneSelection.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ModelConfiguration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ModelEndpointConfiguration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ModelUsage.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ModelValidationRequestBuilder.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/PrivateFile.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ProcessingFeedback.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ProductPreferences.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/QASimulatedInputConfiguration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/RecordingEscapeCancellation.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/RewriteFeedbackMotion.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/RewritePromptConfiguration.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/SettingsPage.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/SetupReadiness.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/ShortcutStateMachine.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/SpeechPipeline.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/SystemFeedback.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/SystemStates.swift /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInputCore/Waveform.swift /Users/panghu/work/voice-input-ub-mode/mac-app/scripts/test-waveform-display-cadence.swift -o /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/waveform-display-cadence
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 4.718 秒。

### waveform-display-cadence

```sh
/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/waveform-display-cadence
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.346 秒。

### input-cancellation-compile

```sh
swiftc -parse-as-library -swift-version 5 -target arm64-apple-macosx14.0 -I /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/Modules /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ASRModelSwitchPolicy.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/AccessibilityPermissionRestart.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ApplicationVersion.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/CompletionSoundGate.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/CompletionTextInputTargetPolicy.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/CrossApplicationTextInsertion.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/CrossApplicationTextInsertionPlan.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/CrossApplicationTextTargetGate.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/DailyCharacterStatistics.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/DiagnosticLog.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/DoubaoRealtimeASRProtocol.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/FunctionKeyEdgeState.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/InputCompletionNavigationPolicy.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/InputHistory.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/LocalModelConfiguration.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/MicrophoneRecoveryPolicy.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/MicrophoneSelection.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ModelConfiguration.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ModelEndpointConfiguration.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ModelUsage.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ModelValidationRequestBuilder.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/PrivateFile.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ProcessingFeedback.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ProductPreferences.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/QASimulatedInputConfiguration.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/RecordingEscapeCancellation.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/RewriteFeedbackMotion.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/RewritePromptConfiguration.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/SettingsPage.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/SetupReadiness.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/ShortcutStateMachine.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/SpeechPipeline.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/SystemFeedback.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/SystemStates.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputCore.build/Waveform.swift.o /Users/panghu/work/voice-input-ub-mode/mac-app/Sources/VoiceInput/CrossApplicationTextInputClient.swift /Users/panghu/work/voice-input-ub-mode/mac-app/scripts/test-input-cancellation.swift -o /var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/input-cancellation
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.503 秒。

### input-cancellation

```sh
/var/folders/t3/fx5s2xc16_5cpqkptqs2gnnc0000gn/T/voiceinput-regression-b4_y95wa/input-cancellation
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.341 秒。

### web-build

```sh
npm run build
```

工作目录：`/Users/panghu/work/voice-input-ub-mode/prototype`；退出 0；耗时 1.621 秒。

### web-test

```sh
npm run test
```

工作目录：`/Users/panghu/work/voice-input-ub-mode/prototype`；退出 0；耗时 0.296 秒。

### live-models

```sh
zsh mac-app/scripts/test-model-usage-clients.sh --live --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json'
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 4.160 秒。

### integration-tools-build

```sh
swift build --package-path mac-app -c release
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 3.421 秒。

### live-asr-streaming

```sh
/Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputDoubaoASRIntegrationTests --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json'
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 7.229 秒。

### live-rewrite

```sh
/Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputRewriteIntegrationTests --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json' --env /Users/panghu/work/voice-input/.env.integration.local --expected-model doubao-seed-2-0-mini-260428
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.266 秒。

### live-formatting

```sh
/Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputRewriteIntegrationTests --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json' --env /Users/panghu/work/voice-input/.env.integration.local --expected-model doubao-seed-2-0-mini-260428 --formatting-cases
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 2.618 秒。

### live-custom-prompt

```sh
/Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputRewriteIntegrationTests --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json' --env /Users/panghu/work/voice-input/.env.integration.local --expected-model doubao-seed-2-0-mini-260428 --settings-prompt-case
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 0.882 秒。

### live-configuration-transfer

```sh
/Users/panghu/work/voice-input-ub-mode/mac-app/.build/arm64-apple-macosx/release/VoiceInputRewriteIntegrationTests --config '/Users/panghu/Library/Application Support/VoiceInput/model-config.json' --env /Users/panghu/work/voice-input/.env.integration.local --expected-model doubao-seed-2-0-mini-260428 --settings-config-transfer-case
```

工作目录：`/Users/panghu/work/voice-input-ub-mode`；退出 0；耗时 1.213 秒。
