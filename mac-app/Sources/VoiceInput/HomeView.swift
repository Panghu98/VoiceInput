import SwiftUI
import VoiceInputCore

struct HomeView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var resultExpanded = false

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: WorkbenchLayout.spacing) {
                    HStack(spacing: 12) {
                        Text("把想法，变成文字。").font(AppTypography.pageTitle)
                        Spacer(minLength: 4)
                        HomeMicrophoneButton(microphone: model.microphoneSettings) { model.showSettings(.input) }
                    }
                    overview
                    HStack(alignment: .top, spacing: 12) {
                        voiceCard
                        writingModes
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    recentInput
                    Spacer(minLength: 0)
                    footer
                }
                .padding(.horizontal, WorkbenchLayout.horizontalPadding)
                .padding(.vertical, WorkbenchLayout.verticalPadding)
                .frame(minHeight: geometry.size.height, alignment: .top)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: model.lastInput) { _, _ in resultExpanded = false }
        .accessibilityIdentifier("home-page")
    }

    private var overview: some View {
        HStack(spacing: 10) {
            metric("今日输入", value: model.todayStatistics?.totalCharacters.formatted() ?? "—", unit: "字")
            metric("平均输入速度", value: averageSpeed, unit: "字/分钟")
            Button { model.selectedPage = .statistics } label: {
                WorkbenchCard {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("用量与趋势").font(AppTypography.sectionTitle)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.right").font(AppTypography.secondary)
                        }
                        Text("查看近 3 个月用量").font(AppTypography.secondary).foregroundStyle(.secondary)
                    }.frame(height: 44, alignment: .leading)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("查看用量统计")
        }
        .help(model.todayStatisticsNotice ?? "按本机今天完成的最终文字统计；速度为有录音时长的字数除以录音分钟。")
    }

    private func metric(_ title: String, value: String, unit: String) -> some View {
        WorkbenchCard {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(AppTypography.secondary).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value).font(.system(size: 23, weight: .medium)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(unit).font(AppTypography.secondary).foregroundStyle(.secondary)
                }
            }.frame(height: 44, alignment: .leading)
        }.accessibilityElement(children: .combine)
    }

    private var averageSpeed: String {
        model.todayStatistics?.averageCharactersPerMinute?.rounded().formatted(.number.precision(.fractionLength(0))) ?? "—"
    }

    private var voiceCard: some View {
        WorkbenchCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("语音输入").font(AppTypography.sectionTitle)
                    Spacer()
                    Text(model.shortcutConfiguration.displayName)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                }
                Text(model.effectiveShortcutMode == .hold
                     ? "按住 \(model.shortcutConfiguration.displayName) 说话，松开完成。"
                     : "按 \(model.shortcutConfiguration.displayName) 开始，再按一次完成。")
                    .font(AppTypography.primary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Divider()
                HStack(spacing: 6) {
                    Circle().fill(model.configurationIssues.isEmpty ? Color.green : .red)
                        .frame(width: 6, height: 6).accessibilityHidden(true)
                    Text(model.isInputBusy ? "输入进行中" : model.configurationIssues.isEmpty ? "已经就绪" : model.configurationStatusTitle)
                        .font(AppTypography.secondary).foregroundStyle(.secondary).lineLimit(1)
                        .help(model.configurationStatusDetail)
                    Spacer(minLength: 0)
                    Button("快捷键设置") { model.showSettings(.input) }.controlSize(.small)
                }
            }.frame(minHeight: 99, maxHeight: .infinity, alignment: .top)
        }
    }

    private var writingModes: some View {
        WorkbenchCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("输出模式").font(AppTypography.sectionTitle)
                    Spacer()
                    Text("下一次输入生效").font(AppTypography.secondary).foregroundStyle(.secondary)
                }.frame(height: 21)
                Picker("输出模式", selection: Binding(
                    get: { model.productPreferences.writingMode },
                    set: { model.selectWritingMode($0) }
                )) {
                    Text("原声").tag(WritingMode.verbatim)
                    Text("轻量改写").tag(WritingMode.rewrite)
                }
                .pickerStyle(.segmented).labelsHidden().disabled(model.isInputBusy)
                .accessibilityLabel("输出模式")
                Divider()
                if model.productPreferences.writingMode == .rewrite && !model.hasRewriteAPIKey {
                    Button("配置轻量改写") { model.showSettings(.models) }.controlSize(.small)
                } else {
                    Text(model.productPreferences.writingMode.detail)
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(minHeight: 99, maxHeight: .infinity, alignment: .top)
        }
    }

    private var recentInput: some View {
        WorkbenchCard {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text("最近一次输入").font(AppTypography.sectionTitle)
                    if let result = model.lastInput {
                        Text(result.writingMode?.displayName ?? "旧记录")
                            .font(AppTypography.secondary).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let result = model.lastInput {
                        Button("复制") { model.copyHistoryEntry(result) }
                            .accessibilityLabel("复制最近输入的最终结果")
                    }
                    Button("查看历史") { model.selectedPage = .history }
                }.buttonStyle(.plain).font(AppTypography.secondary)
                if let result = model.lastInput {
                    Text(result.rewrittenText).font(AppTypography.primary)
                        .lineLimit(resultExpanded ? nil : 2).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Divider()
                    HStack(alignment: .top, spacing: 8) {
                        Text("原声对照").font(AppTypography.secondary).foregroundStyle(.secondary)
                        Text(result.rawText).font(AppTypography.secondary).foregroundStyle(.secondary)
                            .lineLimit(resultExpanded ? nil : 1).textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack {
                        Text(result.timestamp, format: .dateTime.month().day().hour().minute())
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("复制原声") { model.copyHistoryEntry(result, raw: true) }
                        Button(resultExpanded ? "收起" : "展开全文") { resultExpanded.toggle() }
                            .accessibilityValue(resultExpanded ? "已展开" : "已收起")
                    }.font(AppTypography.secondary).buttonStyle(.plain)
                } else {
                    Text("完成语音输入后，结果和原声会显示在这里。")
                        .font(AppTypography.primary).foregroundStyle(.secondary).padding(.vertical, 18)
                }
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Divider()
            HStack {
                Text(model.productPreferences.historyEnabled
                     ? "历史记录只保存在本机 · 保留 \(model.productPreferences.historyRetention.title)"
                     : "最近结果仅本次会话可见")
                Spacer(minLength: 8)
                Button("版本 " + ApplicationVersion(infoDictionary: Bundle.main.infoDictionary).displayName) {
                    model.showSettings(.about)
                }.buttonStyle(.plain)
            }.font(AppTypography.secondary).foregroundStyle(.secondary)
        }
    }
}

private struct HomeMicrophoneButton: View {
    @ObservedObject var microphone: MicrophoneSettingsModel
    let action: () -> Void

    private var title: String {
        if microphone.disconnectedSelection { return (microphone.selectedName ?? "麦克风") + " · 未连接" }
        return microphone.selectedUID == nil ? "跟随系统默认" : microphone.currentDevice?.name ?? microphone.selectedName ?? "麦克风"
    }

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "mic")
                .font(AppTypography.secondary).lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(Color.primary.opacity(0.035), in: Capsule())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).frame(maxWidth: 200, alignment: .trailing)
        .help(microphone.currentDeviceDescription)
        .accessibilityLabel("麦克风：\(title)，\(microphone.currentDeviceDescription)")
    }
}
