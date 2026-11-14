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
            versionRow("当前版本", value: version.displayName)
                .accessibilityIdentifier("about-version")
            versionRow("版本号", value: version.shortVersion ?? "开发构建")
            versionRow("构建号", value: version.buildNumber ?? "—")
            Divider()
            Link("查看发布版本…", destination: URL(string: "https://github.com/Panghu98/VoiceInput/releases")!)
                .help("在浏览器中打开声流的 GitHub 发布页")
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
