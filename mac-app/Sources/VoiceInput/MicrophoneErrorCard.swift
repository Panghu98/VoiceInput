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
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text("无法连接麦克风")
                    .font(.system(size: 13, weight: .medium))
                    .fixedSize()
                Spacer(minLength: 4)
                Button("重试", action: onRetry)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canRetry)
                    .focused($retryFocused)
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
                .frame(height: 32)
                .padding(.horizontal, 9)
                .padding(.vertical, 9)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 11))
        }
        .frame(width: RecorderOverlayLayout.width - 16)

        .frame(width: RecorderOverlayLayout.width, height: RecorderOverlayLayout.height)
        .clipShape(RoundedRectangle(cornerRadius: RecorderOverlayLayout.cornerRadius, style: .continuous))
        .background { RecorderCardShell(cornerRadius: RecorderOverlayLayout.cornerRadius) }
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
