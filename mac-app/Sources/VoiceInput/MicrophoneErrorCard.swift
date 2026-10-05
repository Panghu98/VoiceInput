import Accessibility
import AppKit
import SwiftUI

struct MicrophoneErrorCard: View {
    let canRetry: Bool
    let retryHint: String
    let onRetry: () -> Void
    @FocusState private var retryFocused: Bool

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 9) {
                Image(systemName: "mic.slash")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text("无法连接麦克风")
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize()
                Spacer(minLength: 4)
                Button("重试", action: onRetry)
                    .buttonStyle(MicrophoneRetryButtonStyle())
                    .disabled(!canRetry)
                    .focused($retryFocused)
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(retryFocused ? Color.accentColor : .clear, lineWidth: 2)
                            .padding(-2)
                            .allowsHitTesting(false)
                    }
                    .help(retryHint)
                    .accessibilityIdentifier("recorder-microphone-retry")
                    .accessibilityHint(canRetry ? "重新检查麦克风并开始录音" : retryHint)
            }
            .padding(.horizontal, 5)
            .frame(height: 36)

            Text("请检查设备连接")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 16)
                .padding(.horizontal, 9)
                .padding(.vertical, 9)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
        }
        .frame(width: 272)
        .padding(.top, 6)
        .frame(width: 288, height: 86, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background { RecorderCardShell(cornerRadius: 18) }
        .frame(width: 288, height: 102, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recorder-microphone-error")
        .accessibilityHint("按 Esc 收起")
        .onAppear {
            let action = canRetry ? "可点击重试" : retryHint
            AccessibilityNotification.Announcement("无法连接麦克风。请检查设备连接。\(action)，按 Esc 收起。")
                .post()
        }
    }
}

private struct MicrophoneRetryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .frame(width: 50, height: 24)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.08)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.65 : 1) : 0.45)
    }
}
