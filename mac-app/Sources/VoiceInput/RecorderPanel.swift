import SwiftUI
import VoiceInputCore

struct RecorderPanel: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @State private var lastCapsuleState: RecorderUIState?

    private var title: String {
        switch model.recorderState {
        case .idle: "待命"
        case .starting: "正在准备"
        case .recording: "正在听"
        case .processing, .completed: model.processingFeedback.title
        case .cancelled: "已取消"
        case .microphoneUnavailable: "无法连接麦克风"
        case .blocked: "无法完成"
        }
    }

    private var hint: String {
        switch model.recorderState {
        case .idle:
            model.effectiveShortcutMode == .hold
                ? "按住 \(model.shortcutConfiguration.displayName) 开始说话"
                : "按 \(model.shortcutConfiguration.displayName) 开始说话"
        case .starting: "麦克风就绪后开始说话"
        case .recording:
            model.liveTranscript.isEmpty ? "请开始说话" : model.liveTranscript
        case .processing, .completed: model.processingFeedback.detail
        case .cancelled: "没有写入内容"
        case .microphoneUnavailable: "请检查设备连接"
        case .blocked: model.recorderStatusMessage.isEmpty ? "请检查设置后重试" : model.recorderStatusMessage
        }
    }

    private var formattedTime: String {
        String(format: "%02d:%02d", model.elapsedSeconds / 60, model.elapsedSeconds % 60)
    }

    private var recordingActionHint: String {
        if model.isMouseRetryRecording && model.effectiveShortcutMode == .hold {
            return "点击结束 · Esc 取消"
        }
        return model.effectiveShortcutMode == .hold
            ? "松开结束 · Esc 取消"
            : "再按 \(model.shortcutConfiguration.displayName) 结束 · Esc 取消"
    }

    private var actionHint: String {
        switch model.recorderState {
        case .starting: "点击或按 Esc 取消准备"
        case .recording: recordingActionHint
        default: hint
        }
    }

    private var usesStateCapsule: Bool {
        capsuleState != nil
    }

    // Keep the final card intact while the native window fades after logical idle.
    private var capsuleState: RecorderUIState? {
        switch model.recorderState {
        case .starting, .recording, .cancelled:
            model.recorderState
        case .processing:
            model.processingFeedback.overlayStyle == .compactLoading ? .processing : nil
        case .completed:
            model.processingFeedback.overlayStyle == .compactSuccess ? .completed : nil
        case .idle:
            lastCapsuleState
        case .blocked, .microphoneUnavailable:
            nil
        }
    }

    private var trailingStatus: String {
        switch model.recorderState {
        case .recording:
            formattedTime
        case .processing:
            ProcessingDurationFormatter.elapsed(seconds: model.processingElapsedSeconds)
        case .completed:
            ""
        case .blocked where model.hasProcessingElapsed:
            ProcessingDurationFormatter.total(seconds: model.processingElapsedSeconds)
        case .idle, .starting, .cancelled, .blocked, .microphoneUnavailable:
            model.shortcutConfiguration.displayName
        }
    }

    private var isReadOnlyStateCapsule: Bool {
        usesStateCapsule && model.recorderState != .starting && model.recorderState != .recording
    }

    var body: some View {
        Group {
            if model.recorderState == .microphoneUnavailable {
                MicrophoneErrorCard(
                    canRetry: model.canRetryMicrophoneConnection,
                    retryHint: model.microphoneConnectionHint,
                    onRetry: { model.retryMicrophoneConnection() }
                )
            } else {
                recorderActionButton
            }
        }
        .onExitCommand { model.handleEscape() }
        .onChange(of: model.recorderState) { _, state in
            if state != .idle { lastCapsuleState = capsuleState }
            if state == .completed && !usesStateCapsule { model.completionFeedbackDidAppear() }
        }
    }

    private var recorderActionButton: some View {
        Button(action: primaryAction) {
            Group {
                if usesStateCapsule {
                    FluidRecorderCard(state: capsuleState ?? model.recorderState, transcript: model.liveTranscript,
                                      levels: model.audioLevels, time: formattedTime,
                                      reduceMotion: accessibilityReduceMotion,
                                      onCompletionPresented: { model.completionFeedbackDidAppear() })
                } else {
                    detailedOverlay
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(
            !usesStateCapsule
                && (
                    model.recorderState == .processing
                        || model.recorderState == .completed
                        || (model.recorderState != .recording && model.microphoneState != .authorized)
                )
        )
        .allowsHitTesting(!isReadOnlyStateCapsule)
        .accessibilityRespondsToUserInteraction(!isReadOnlyStateCapsule)
        .accessibilityIdentifier(usesStateCapsule ? "recorder-state-capsule" : "recorder-detailed-overlay")
        .accessibilityLabel(accessibilityLabel)
        .accessibilityValue(accessibilityValue)
        .accessibilityHint(actionHint)
    }


    private var detailedOverlay: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                statusIcon
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13, weight: .semibold))
                    Group {
                        if model.recorderState == .recording && !model.liveTranscript.isEmpty {
                            RecorderLiveTranscript(text: model.liveTranscript)
                        } else if !hint.isEmpty {
                            Text(hint).lineLimit(1)
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    if model.recorderState == .recording {
                        LiveWaveform(samples: model.audioLevels)
                    } else {
                        Color.clear
                    }
                }
                .frame(width: 136, height: 38, alignment: .trailing)
            }
            .padding(.horizontal, 14)
            .frame(height: 55)

            if model.recorderState != .completed {
                HStack(spacing: 12) {
                    Color.clear.frame(width: 30)
                    Text(footerStatus)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(trailingStatus)
                        .font(.caption2.monospaced())
                        .frame(width: 136, alignment: .trailing)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.54), in: RoundedRectangle(cornerRadius: 11))
            }
        }
        .frame(width: 410, height: model.recorderState == .completed ? 55 : 89)
        .background {
            RoundedRectangle(cornerRadius: 18)
                .fill(.ultraThinMaterial)
                .overlay {
                    if model.recorderState == .completed {
                        RoundedRectangle(cornerRadius: 18).fill(Color.green.opacity(0.12))
                    }
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .overlay(
            RoundedRectangle(cornerRadius: 18).stroke(
                model.recorderState == .completed
                    ? Color.green.opacity(0.32)
                    : Color.primary.opacity(0.1)
            )
        )
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }

    private var footerStatus: String {
        switch model.recorderState {
        case .idle: model.microphoneState == .authorized ? "随时可以开始" : "需要授权"
        case .starting: actionHint
        case .recording: recordingActionHint
        case .processing: ""
        case .completed: ""
        case .cancelled: "未写入"
        case .microphoneUnavailable: "按 Esc 收起"
        case .blocked: "未写入"
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        let icon = switch model.recorderState {
        case .idle, .starting: "mic.fill"
        case .recording: "waveform"
        case .processing: "cloud"
        case .completed: "checkmark"
        case .cancelled: "xmark"
        case .blocked, .microphoneUnavailable: "mic.slash"
        }
        Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(model.recorderState == .completed ? Color.green : Color.primary)
            .frame(width: 30, height: 30)
            .background(
                model.recorderState == .completed ? Color.green.opacity(0.13) : Color(nsColor: .controlBackgroundColor).opacity(0.55),
                in: RoundedRectangle(cornerRadius: 9)
            )
    }

    private func primaryAction() {
        switch model.recorderState {
        case .starting: model.cancelRecording()
        case .recording: model.finishRecording()
        case .processing, .completed, .cancelled: break
        default: model.performMicrophoneAction()
        }
    }

    private var accessibilityLabel: String {
        switch model.recorderState {
        case .processing, .completed:
            model.processingFeedback.accessibilityLabel
        case .idle, .starting, .recording, .cancelled, .blocked, .microphoneUnavailable:
            title
        }
    }

    private var accessibilityValue: String {
        switch model.recorderState {
        case .starting:
            hint
        case .recording where !model.liveTranscript.isEmpty:
            "实时转写：\(model.liveTranscript)，录音时长 \(formattedTime)"
        case .recording:
            "录音时长 \(formattedTime)"
        case .idle, .processing, .completed, .cancelled, .blocked, .microphoneUnavailable:
            ""
        }
    }
}


struct RecorderLiveTranscript: View {
    let text: String
    private let endAnchor = "recorder-live-transcript-end"
    @State private var followsTail = true

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(text)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id(endAnchor)
                        .onAppear { followsTail = true }
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { scrollToEnd(proxy) }
            .onChange(of: text) { _, _ in if followsTail { scrollToEnd(proxy) } }
            .modifier(TranscriptScrollTracking(followsTail: $followsTail))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("实时转写")
        .accessibilityValue(text)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo(endAnchor, anchor: .bottom)
        }
    }
}

private struct TranscriptScrollTracking: ViewModifier {
    @Binding var followsTail: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.onScrollPhaseChange { _, phase, context in
                if phase == .interacting { followsTail = false }
                if phase == .idle {
                    let geometry = context.geometry
                    followsTail = geometry.contentOffset.y + geometry.containerSize.height >= geometry.contentSize.height - 2
                }
            }
        } else {
            content
        }
    }
}
