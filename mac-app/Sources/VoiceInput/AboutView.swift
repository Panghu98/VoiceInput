import SwiftUI
import VoiceInputCore

struct AboutView: View {
    @EnvironmentObject private var model: ApplicationModel
    private var version: ApplicationVersion { ApplicationVersion(infoDictionary: Bundle.main.infoDictionary) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                Image(systemName: "waveform").font(.system(size: 34))
                    .frame(width: 64, height: 64)
                    .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 5) {
                    Text("声流").font(.system(size: 24, weight: .semibold))
                    Text("用声音完成输入。").foregroundStyle(.secondary)
                }
            }
            Divider()
            versionRow("版本号", value: version.displayName)
                .accessibilityLabel(version.accessibilityDescription)
                .accessibilityIdentifier("about-version")
            Divider()
            ReleaseCheckRow(currentVersion: version.shortVersion)
            Divider()
            HStack {
                Text("诊断日志").foregroundStyle(.secondary)
                Spacer()
                Button("在 Finder 中显示") { model.openDiagnosticLogInFinder() }
            }.help("仅记录阶段、耗时和脱敏错误；当前日志与 4 份轮转。")
        }
    }

    private func versionRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).font(.system(.body, design: .monospaced)).foregroundStyle(.secondary)
                .textSelection(.enabled)
        }.accessibilityElement(children: .combine)
    }
}

private struct ReleaseCheckRow: View {
    let currentVersion: String?
    @State private var checking = false
    @State private var result: ReleaseCheck?

    var body: some View {
        HStack(spacing: 10) {
            Button("检查新版本") { checking = true }
                .disabled(checking)
                .accessibilityIdentifier("check-for-updates")
                .help("与 GitHub 最新正式版比较，不会自动下载")
            if checking {
                ProgressView().controlSize(.small).accessibilityLabel("正在检查新版本")
            } else if let result {
                message(for: result)
                    .font(AppTypography.secondary)
                    .accessibilityIdentifier("update-check-result")
            }
            Spacer(minLength: 0)
            if !checking, case .available = result {
                Link("前往下载…", destination: URL(string: "https://github.com/Panghu98/VoiceInput/releases/latest")!)
            } else {
                Link("查看发布版本…", destination: URL(string: "https://github.com/Panghu98/VoiceInput/releases")!)
            }
        }
        .task(id: checking) {
            guard checking else { return }
            let outcome = await ReleaseCheck.latest(for: currentVersion)
            guard !Task.isCancelled else { return }
            result = outcome
            checking = false
        }
    }

    private func message(for result: ReleaseCheck) -> Text {
        switch result {
        case .current: Text("已是最新版本")
        case .available(let version): Text("发现新版本 \(version)").bold()
        case .ahead: Text("本机版本高于 GitHub 最新版")
        case .invalidVersion: Text("无法识别版本号，请查看发布页")
        case .rateLimited: Text("检查次数过多，请稍后再试")
        case .unavailable: Text("无法获取最新版本，请稍后重试")
        }
    }
}
