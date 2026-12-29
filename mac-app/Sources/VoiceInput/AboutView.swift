import Accessibility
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
            ReleaseCheckRow(updates: model.updates) { model.performUpdateAction() }
            Divider()
            HStack {
                Text("诊断日志").foregroundStyle(.secondary)
                Spacer()
                Button("在 Finder 中显示") { model.openDiagnosticLogInFinder() }
            }.help("仅记录阶段、耗时和脱敏错误；当前日志与 4 份轮转。")
            ReleaseHistory()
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
    @ObservedObject var updates: UpdateController
    let action: () -> Void

    private var labels: (message: String, button: String) {
        switch updates.state {
        case .idle: ("尚未检查更新", "检查更新")
        case .checking: ("正在检查更新…", "检查中…")
        case .current: ("已是最新版本", "重新检查")
        case .ahead: ("本机版本比发布版更新", "重新检查")
        case .available(let version): ("发现新版本 \(version)", "更新到最新版本")
        case .installing(let version): ("正在更新至 \(version)…", "更新中…")
        case .failed(let message): (message, "重试")
        }
    }

    private var isBusy: Bool {
        switch updates.state {
        case .checking, .installing: true
        default: false
        }
    }

    var body: some View {
        let button = Button(action: action) { Text(labels.button).frame(minWidth: 96) }
            .fixedSize()
            .disabled(isBusy)
            .accessibilityIdentifier("check-for-updates")
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("软件更新")
                HStack(spacing: 6) {
                    statusIcon.accessibilityHidden(true)
                    Text(verbatim: labels.message)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("update-check-result")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(minHeight: 19)
            }
            Spacer(minLength: 0)
            if case .available(let version) = updates.state {
                button.buttonStyle(.borderedProminent)
                    .accessibilityLabel("更新到最新版本 \(version)")
            } else {
                button
            }
        }
        .frame(minHeight: 44)
        .onChange(of: labels.message) { _, message in
            if !isBusy { AccessibilityNotification.Announcement(message).post() }
        }
    }

    @ViewBuilder private var statusIcon: some View {
        switch updates.state {
        case .idle: EmptyView()
        case .checking, .installing: ProgressView().controlSize(.small)
        case .current, .ahead: Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
        case .available: Image(systemName: "arrow.up.circle.fill").foregroundStyle(Color.accentColor)
        case .failed: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
        }
    }
}

private struct ReleaseHistory: View {
    @State private var expanded = false
    @State private var notes: [ReleaseNote]?
    @State private var failed = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 3) {
                    Text("查看版本记录")
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .imageScale(.small).accessibilityHidden(true)
                }
                .foregroundStyle(Color.accentColor)
                .frame(minHeight: 27)
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "已展开" : "已收起")
            .accessibilityIdentifier("release-history")
            if expanded {
                if let notes {
                    if notes.isEmpty { Text("暂无版本记录").foregroundStyle(.secondary) }
                    ForEach(notes.indices, id: \.self) { index in
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            Text(verbatim: notes[index].version).fontWeight(.medium).monospacedDigit()
                            Text(verbatim: notes[index].body.components(separatedBy: .newlines).first ?? "")
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if failed {
                    HStack {
                        Text("无法获取版本记录").foregroundStyle(.secondary)
                        Button("重试") { failed = false }.accessibilityLabel("重试获取版本记录")
                    }
                } else {
                    ProgressView("正在获取版本记录…").controlSize(.small)
                        .task {
                            do {
                                let history = try await ReleaseCheck.history()
                                if !Task.isCancelled { notes = history }
                            } catch {
                                if !Task.isCancelled { failed = true }
                            }
                        }
                }
            }
        }
        .font(.system(size: 12))
    }
}
