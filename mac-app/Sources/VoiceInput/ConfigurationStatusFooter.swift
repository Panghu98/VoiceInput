import SwiftUI

struct ConfigurationStatusFooter: View {
    let ready: Bool
    let title: String
    let detail: String
    let canNavigate: Bool
    let isBusy: Bool
    var action: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0)
            if !ready && canNavigate {
                Button(action: action) {
                    label
                        .padding(8)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(detail)
                .accessibilityHint("打开需要补充配置的页面")
            } else {
                label
                    .padding(8)
            }
        }
        .font(AppTypography.secondary)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 20)
        .background(Color(nsColor: .windowBackgroundColor))
        .help(detail)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(detail)
        .accessibilityIdentifier("configuration-readiness-status")
    }

    private var label: some View {
        HStack(spacing: 7) {
            Circle().fill(ready ? Color.green : Color.red).frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(ready ? "已配置" : "未配置")
                .foregroundStyle(.secondary)
        }
    }
}
