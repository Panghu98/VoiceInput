import AppKit
import SwiftUI

enum RecorderOverlayLayout {
    static let width: CGFloat = 288
    static let height: CGFloat = 102
    static let cornerRadius: CGFloat = 18
}

/// All recorder states keep the same footprint; only their content changes.
struct FluidRecorderCard: View {
    let state: RecorderUIState
    let transcript: String
    let levels: [Double]
    let time: String
    let reduceMotion: Bool
    var onCompletionPresented: () -> Void = {}

    private var isListening: Bool { state == .starting || state == .recording }
    private var recordingText: String {
        state == .starting ? "麦克风就绪后开始说话" : transcript.isEmpty ? "请开始说话" : transcript
    }

    var body: some View {
        ZStack {
            if isListening {
                recordingContent
                    .transition(.opacity)
            } else {
                feedbackContent
                    .transition(.opacity)
            }
        }
        .frame(width: RecorderOverlayLayout.width, height: RecorderOverlayLayout.height)
        .clipShape(RoundedRectangle(cornerRadius: RecorderOverlayLayout.cornerRadius, style: .continuous))
        .background { RecorderCardShell(cornerRadius: RecorderOverlayLayout.cornerRadius) }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: isListening)
        .accessibilityElement(children: .ignore)
        .task(id: state) {
            if state == .completed { onCompletionPresented() }
        }
    }

    private var recordingContent: some View {
        VStack(spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: state == .starting ? "mic.fill" : "waveform")
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(state == .starting ? "正在准备" : "正在听")
                    .font(.system(size: 13, weight: .medium))
                Spacer(minLength: 4)
                LiveWaveform(samples: state == .recording ? levels : [])
                Text(state == .starting ? "取消" : time)
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 34, alignment: .trailing)
            }
            .padding(.horizontal, 5)
            .frame(height: 36)

            RecorderLiveTranscript(text: recordingText)
                .font(.system(size: 12))
                .foregroundStyle(transcript.isEmpty || state == .starting ? .secondary : .primary)
                .frame(height: 32)
                .padding(.horizontal, 9)
                .padding(.vertical, 9)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
        }
        .frame(width: RecorderOverlayLayout.width - 16)
    }

    private var feedbackContent: some View {
        HStack(spacing: 10) {
            Group {
                if state == .processing {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: state == .completed ? "checkmark.circle.fill" : "xmark.circle")
                        .font(.system(size: 20, weight: .regular))
                        .foregroundStyle(state == .completed ? Color.green : Color.secondary)
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
            Text(state == .cancelled ? "已取消" : state == .completed ? "输入完成" : "正在处理")
                .font(.system(size: 13, weight: .medium))
        }
    }
}

struct RecorderCardShell: View {
    let cornerRadius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if reduceTransparency {
            shape.fill(Color(nsColor: .windowBackgroundColor))
                .overlay(shape.stroke(Color.primary.opacity(0.08)))
        } else if #available(macOS 26.0, *) {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape.fill(.regularMaterial)
                .overlay(shape.stroke(Color.primary.opacity(0.08)))
                .shadow(color: .black.opacity(0.10), radius: 10, y: 4)
        }
    }
}
