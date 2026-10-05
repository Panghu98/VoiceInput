import SwiftUI
import VoiceInputCore

struct HomeView: View {
    @EnvironmentObject private var model: ApplicationModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    Text("主页").font(AppTypography.pageTitle)
                    Spacer()
                    Text("今日生成 \(model.todayGeneratedCharacterCount.formatted()) 字")
                        .font(AppTypography.secondary)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("今日通过语音生成 \(model.todayGeneratedCharacterCount) 个字符")
                }

                permissionCard

                writingModeSection
                Divider()
                recentInputSection
            }
            .padding(28)
            .padding(.bottom, 36)
            .frame(maxWidth: 900, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var writingModeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("输出模式").font(AppTypography.sectionTitle)
            Picker("输出模式", selection: Binding(
                get: { model.productPreferences.writingMode },
                set: { model.selectWritingMode($0) }
            )) {
                ForEach(WritingMode.allCases) { mode in
                    Text(mode.displayName).tag(mode)
                        .help(mode.detail)
                        .accessibilityHint(mode.detail)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("输出模式")
            .help(model.productPreferences.writingMode.detail)
        }
    }

    private var recentInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("最近一次输入").font(AppTypography.sectionTitle)
            if let result = model.lastInput {
                recentInputCard(result)
            } else {
                Text("完成语音输入后，结果会显示在这里。")
                    .font(AppTypography.primary)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func recentInputCard(_ result: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(result.timestamp, format: .dateTime.year().month().day().hour().minute())
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                Spacer()
                Button("复制") { model.copyRecentInputResult() }
                Button("查看历史") { model.showRecentInputInHistory() }
            }

            Text(result.rewrittenText)
                .font(AppTypography.primary)
                .lineSpacing(6)
                .lineLimit(6)
                .textSelection(.enabled)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))

            Text(model.isHistoryEntryPersisted(result.id) ? "已保存到本机" : "仅本次会话 · 5 分钟内可查看")
                .font(AppTypography.secondary)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionCard: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(model.microphoneState == .authorized ? "语音输入" : model.microphoneState.title)
                    .font(AppTypography.sectionTitle)
                Text(permissionDescription)
                    .font(AppTypography.primary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            Button(permissionActionTitle) { model.performMicrophoneAction() }
                .buttonStyle(.borderedProminent)
                .fixedSize()
                .accessibilityLabel(permissionActionTitle)
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
    }

    private var permissionDescription: String {
        switch model.microphoneState {
        case .authorized:
            model.effectiveShortcutMode == .hold
                ? "按住 \(model.shortcutConfiguration.displayName) 说话，松开完成。"
                : "按 \(model.shortcutConfiguration.displayName) 开始，再按一次完成。"
        case .notDetermined: "允许访问麦克风后，即可开始语音输入。"
        case .denied: "请在“隐私与安全性 → 麦克风”中允许声流。"
        case .restricted: "系统限制了麦克风访问，请联系设备管理员。"
        case .unknown: "无法读取麦克风状态，请打开系统设置检查。"
        }
    }

    private var permissionActionTitle: String {
        switch model.microphoneState {
        case .authorized: "开始录音"
        case .notDetermined: "授权麦克风"
        case .denied, .restricted, .unknown: "打开系统设置"
        }
    }
}
