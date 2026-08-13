import SwiftUI
import VoiceInputCore

struct HomeView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("准备就绪").font(.caption.weight(.bold)).foregroundStyle(.blue)
                    Text("说完，就写好了").font(.system(size: 28, weight: .bold))
                    Text("声流在任何文本框中把自然口语整理成可直接使用的文字。")
                        .foregroundStyle(.secondary)
                }

                permissionCard

                HStack(spacing: 14) {
                    metricCard(
                        icon: "text.word.spacing",
                        title: "今日生成",
                        value: "\(model.todayGeneratedCharacterCount.formatted()) 字",
                        accessibilityLabel: "今日通过语音生成 \(model.todayGeneratedCharacterCount) 个字符"
                    )
                    metricCard(icon: "checkmark.shield", title: "数据边界", value: "云端内容不留存")
                    metricCard(icon: "keyboard", title: "快捷键", value: model.shortcutConfiguration.displayName)
                }

                writingModeSection
                recentInputSection
            }
            .padding(42)
            .padding(.bottom, 130)
            .frame(maxWidth: 920, minHeight: 650, alignment: .topLeading)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var writingModeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("输出模式").font(.headline)
                Text("决定下一次语音输入生成哪一种最终文字。")
                    .font(.callout).foregroundStyle(.secondary)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    ForEach(WritingMode.allCases) { mode in
                        writingModeCard(mode)
                    }
                }
                VStack(spacing: 12) {
                    ForEach(WritingMode.allCases) { mode in
                        writingModeCard(mode)
                    }
                }
            }

            Label(
                "语义保护始终生效：不会补充没有说过的事实，也不会把不确定表达改成确定结论。",
                systemImage: "checkmark.shield.fill"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func writingModeCard(_ mode: WritingMode) -> some View {
        let isSelected = model.productPreferences.writingMode == mode
        return Button {
            model.selectWritingMode(mode)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(mode.displayName).font(.callout.weight(.semibold))
                    Text(mode.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isSelected ? Color.blue.opacity(0.48) : Color.primary.opacity(0.08))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.displayName)\(isSelected ? "，已选择" : "")")
    }

    private var recentInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("最近一次输入").font(.headline)
            if let result = model.lastInput {
                recentInputCard(result)
            } else {
                HStack(spacing: 14) {
                    Image(systemName: "text.bubble")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                        .frame(width: 42, height: 42)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("还没有输入结果").font(.callout.weight(.semibold))
                        Text("完成一次语音输入后，最终文字会显示在这里。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
            }
        }
    }

    private func recentInputCard(_ result: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("最终文字", systemImage: "sparkles")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.blue)
                    Text(result.timestamp, format: .dateTime.year().month().day().hour().minute())
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button("复制", systemImage: "doc.on.doc") { model.copyRecentInputResult() }
                Button("查看历史", systemImage: "arrow.right") { model.showRecentInputInHistory() }
            }

            Text(result.rewrittenText)
                .font(.system(size: 16))
                .lineSpacing(6)
                .lineLimit(6)
                .textSelection(.enabled)
                .padding(15)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.primary.opacity(0.1)))

            Label(
                model.isHistoryEntryPersisted(result.id) ? "已保存到本机" : "仅本次会话 · 5 分钟内可查看",
                systemImage: model.isHistoryEntryPersisted(result.id) ? "externaldrive.fill.badge.checkmark" : "clock.fill"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private var permissionCard: some View {
        HStack(spacing: 16) {
            Image(systemName: permissionIcon)
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(permissionColor)
                .frame(width: 48, height: 48)
                .background(permissionColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
            VStack(alignment: .leading, spacing: 5) {
                Text(model.microphoneState.title).font(.headline)
                Text(permissionDescription).font(.callout).foregroundStyle(.secondary)
            }
            Spacer()
            Button(permissionActionTitle) { model.performMicrophoneAction() }
                .buttonStyle(.borderedProminent)
                .accessibilityLabel(permissionActionTitle)
        }
        .padding(22)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private var permissionIcon: String {
        model.microphoneState == .authorized ? "checkmark.shield.fill" : "mic.badge.xmark"
    }

    private var permissionColor: Color {
        model.microphoneState == .authorized ? .green : (model.microphoneState == .notDetermined ? .blue : .orange)
    }

    private var permissionDescription: String {
        switch model.microphoneState {
        case .authorized: "每次开始录音前都会重新检查；音频引擎按需启动。"
        case .notDetermined: "仅在你开始语音输入时采集声音，点击后才会出现系统授权框。"
        case .denied: "权限已被拒绝，请在“隐私与安全性 → 麦克风”中允许声流。"
        case .restricted: "当前系统策略限制了麦克风访问，请联系设备管理员。"
        case .unknown: "无法读取麦克风状态，请打开系统设置检查。"
        }
    }

    private var permissionActionTitle: String {
        switch model.microphoneState {
        case .authorized: "开始录音检测"
        case .notDetermined: "授权麦克风"
        case .denied, .restricted, .unknown: "打开系统设置"
        }
    }

    private func metricCard(
        icon: String,
        title: String,
        value: String,
        accessibilityLabel: String? = nil
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).foregroundStyle(.blue)
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .leading)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.07)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel ?? "\(title)，\(value)")
    }
}
