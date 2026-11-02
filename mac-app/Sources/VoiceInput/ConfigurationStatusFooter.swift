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
                    Text("去配置").foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityHint("打开需要补充配置的页面")
            } else {
                label
                if !ready { Text("请补齐配置").foregroundStyle(.secondary) }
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
            Text(title)
        }
    }
}
