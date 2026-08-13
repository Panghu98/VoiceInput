import SwiftUI

struct RecorderPanel: View {
    @EnvironmentObject private var model: ApplicationModel

    private var title: String {
        switch model.recorderState {
        case .idle: "待命"
        case .recording: "正在听"
        case .processing: "正在处理"
        case .cancelled: "已取消"
        case .blocked: "无法完成"
        }
    }

    private var hint: String {
        switch model.recorderState {
        case .idle:
            model.effectiveShortcutMode == .hold
                ? "按住 \(model.shortcutConfiguration.displayName) 开始说话"
                : "按 \(model.shortcutConfiguration.displayName) 开始说话"
        case .recording:
            model.liveTranscript.isEmpty ? "请开始说话" : model.liveTranscript
        case .processing: "请稍候"
        case .cancelled: "没有写入内容"
        case .blocked: model.recorderStatusMessage.isEmpty ? "请检查设置后重试" : model.recorderStatusMessage
        }
    }

    private var formattedTime: String {
        String(format: "%02d:%02d", model.elapsedSeconds / 60, model.elapsedSeconds % 60)
    }

    private var recordingActionHint: String {
        model.effectiveShortcutMode == .hold
            ? "松开结束 · Esc 取消"
            : "再按 \(model.shortcutConfiguration.displayName) 结束 · Esc 取消"
    }

    var body: some View {
        Button(action: primaryAction) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    statusIcon
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.system(size: 13, weight: .semibold))
                        Group {
                            if model.recorderState == .recording && !model.liveTranscript.isEmpty {
                                RecorderLiveTranscript(text: model.liveTranscript)
                            } else {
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

                HStack(spacing: 12) {
                    Color.clear.frame(width: 30)
                    Text(footerStatus)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(model.recorderState == .recording ? formattedTime : model.shortcutConfiguration.displayName)
                        .font(.caption2.monospaced())
                        .frame(width: 136, alignment: .trailing)
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(Color.white.opacity(0.54), in: RoundedRectangle(cornerRadius: 11))
            }
            .frame(width: 410, height: 89)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.primary.opacity(0.1)))
            .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
        }
        .buttonStyle(.plain)
        .disabled(
            model.recorderState == .processing
                || (model.recorderState != .recording && model.microphoneState != .authorized)
        )
        .accessibilityLabel(title)
        .accessibilityHint(model.recorderState == .recording ? recordingActionHint : hint)
        .onExitCommand { model.handleEscape() }
    }

    private var footerStatus: String {
        switch model.recorderState {
        case .idle: model.microphoneState == .authorized ? "随时可以开始" : "需要授权"
        case .recording: recordingActionHint
        case .processing: "请稍候"
        case .cancelled: "未写入"
        case .blocked: "未写入"
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        let icon = switch model.recorderState {
        case .idle: "mic.fill"
        case .recording: "waveform"
        case .processing: "cloud"
        case .cancelled: "xmark"
        case .blocked: "mic.slash"
        }
        Image(systemName: icon)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.primary)
            .frame(width: 30, height: 30)
            .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 9))
    }

    private func primaryAction() {
        switch model.recorderState {
        case .recording: model.finishRecording()
        case .processing: break
        default: model.performMicrophoneAction()
        }
    }
}

private struct RecorderLiveTranscript: View {
    let text: String
    private let endAnchor = "recorder-live-transcript-end"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    Text(text)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Color.clear
                        .frame(width: 1, height: 1)
                        .id(endAnchor)
                }
            }
            .scrollIndicators(.hidden)
            .onAppear { scrollToEnd(proxy) }
            .onChange(of: text) { _, _ in scrollToEnd(proxy) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("实时转写")
        .accessibilityValue(text)
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        DispatchQueue.main.async {
            proxy.scrollTo(endAnchor, anchor: .trailing)
        }
    }
}
