import SwiftUI
import VoiceInputCore

struct HomeView: View {
    @EnvironmentObject private var model: ApplicationModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var practiceExpanded = false
    @FocusState private var practiceButtonFocused: Bool
    @State private var usingRawResult = false
    @State private var resultExpanded = false
    @State private var copied = false
    @State private var copyFeedbackTask: Task<Void, Never>?
    @FocusState private var statisticsInfoFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("主页").font(AppTypography.pageTitle)
                statisticsSection
                DailyModelUsageView(snapshot: model.todayModelUsage, notice: model.todayModelUsageNotice)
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
        .onKeyPress(.escape) {
            if model.homeStatisticsExplanationOpen {
                model.homeStatisticsExplanationOpen = false
                return .handled
            }
            if practiceExpanded && !model.isInputBusy {
                practiceExpanded = false
                practiceButtonFocused = true
                return .handled
            }
            return .ignored
        }
        .onChange(of: model.homeStatisticsExplanationOpen) { _, open in
            if !open && model.selectedPage == .home { statisticsInfoFocused = true }
        }
        .onChange(of: model.lastInput) { _, _ in
            usingRawResult = false
            resultExpanded = false
            resetCopyFeedback()
        }
        .onChange(of: usingRawResult) { _, _ in
            resultExpanded = false
            resetCopyFeedback()
        }
        .onDisappear {
            model.homeStatisticsExplanationOpen = false
            practiceExpanded = false
            resetCopyFeedback()
        }
    }

    private var statisticsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text("今日输入").font(AppTypography.primary)
                            Button {
                                model.homeStatisticsExplanationOpen.toggle()
                            } label: {
                                Image(systemName: "info.circle")
                                    .font(AppTypography.primary)
                            }
                            .buttonStyle(.borderless)
                            .focused($statisticsInfoFocused)
                            .help("统计说明")
                            .accessibilityLabel("统计说明")
                            .accessibilityValue(model.homeStatisticsExplanationOpen ? "已展开" : "已收起")
                        }
                        .frame(height: 20, alignment: .leading)
                        statisticValue(model.todayStatistics?.totalCharacters.formatted() ?? "—", unit: "字")
                        Text(model.todayStatistics == nil ? "暂时无法读取" : "按生成文字统计")
                            .font(AppTypography.secondary).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)

                    Divider()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("今日平均速度").font(AppTypography.primary)
                            .frame(height: 20, alignment: .leading)
                        statisticValue(averageSpeed, unit: "字/分钟")
                        Text(speedDescription)
                            .font(AppTypography.secondary).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                }
                .fixedSize(horizontal: false, vertical: true)

                if model.homeStatisticsExplanationOpen {
                    Divider()
                    VStack(alignment: .leading, spacing: 7) {
                        Text("今日输入按本机今天完成的最终文字统计，包含标点、空格；英文按字母计数，常用汉字每字计 1 个字符。")
                        Text("已生成但等待手动粘贴的结果也计入。同一条结果的复制、查看或原声对照不会重复计数。")
                        Text("今日平均速度 = 有时长记录的最终字数 ÷ 对应录音分钟总数。时长按采集到的音频长度计算，包含静音和停顿，不含开始采集前及识别、改写的等待。")
                        Text("旧记录缺少录音时长时，不参与速度计算。今天尚未输入，或没有可用录音时长时，速度显示“—”。")
                    }
                    .font(AppTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))

            if let notice = model.todayStatisticsNotice {
                Text(notice)
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func statisticValue(_ value: String, unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(value).font(.system(size: 28)).monospacedDigit()
            Text(unit).font(AppTypography.secondary).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private var averageSpeed: String {
        guard let speed = model.todayStatistics?.averageCharactersPerMinute else { return "—" }
        return speed.rounded().formatted(.number.precision(.fractionLength(0)))
    }

    private var speedDescription: String {
        guard let statistics = model.todayStatistics else { return "暂时无法读取" }
        if statistics.totalCharacters == 0 { return "完成一次输入后显示" }
        if statistics.averageCharactersPerMinute == nil { return "暂无录音时长" }
        if statistics.timedCharacters < statistics.totalCharacters { return "仅含有时长的记录" }
        return "按录音时长计算"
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
            .disabled(model.isInputBusy)
            .accessibilityLabel("输出模式")
            .help(model.productPreferences.writingMode.detail)
            if model.productPreferences.writingMode == .rewrite && !model.hasRewriteAPIKey {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("轻量改写尚未配置，可先使用原声转写。")
                        .font(AppTypography.secondary)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("配置轻量改写") { model.selectedPage = .models }
                        .disabled(model.isInputBusy)
                    Button("使用原声转写") { model.selectWritingMode(.verbatim) }
                        .disabled(model.isInputBusy)
                }
            }
        }
    }

    private var recentInputSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(recentInputTitle).font(AppTypography.sectionTitle)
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

    private var recentInputTitle: String {
        if let result = model.lastInput, result.id != model.historyEntries.first?.id {
            return "当前查看的输入"
        }
        return "最近一次输入"
    }

    private func recentInputCard(_ result: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(result.timestamp, format: .dateTime.year().month().day().hour().minute())
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                Spacer()
                Button(copied ? "已复制" : "复制") { copyVisibleResult() }
                    .accessibilityLabel(copied ? "已复制" : usingRawResult ? "复制原声" : "复制最终结果")
                Button("查看历史") { model.showRecentInputInHistory() }
            }

            Picker("查看输入内容", selection: $usingRawResult) {
                Text("最终结果").tag(false)
                Text("原声").tag(true)
            }
            .pickerStyle(.segmented)
            .controlSize(.small)
            .labelsHidden()
            .frame(width: 180)
            .accessibilityLabel("查看输入内容")
            .accessibilityHint("只读对照，不改变已输入的文字")

            ExpandableRecentInputText(
                text: usingRawResult ? result.rawText : result.rewrittenText,
                expanded: $resultExpanded
            )
            .id(result.id)

            Text(model.isHistoryEntryPersisted(result.id) ? "已保存到本机" : "仅本次会话 · 5 分钟内可查看")
                .font(AppTypography.secondary)
                .foregroundStyle(.secondary)
        }
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("语音输入").font(AppTypography.sectionTitle)
                    Text(permissionDescription)
                        .font(AppTypography.primary)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 12)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { recordingActions }
                    VStack(alignment: .trailing, spacing: 8) { recordingActions }
                }
                .fixedSize()
            }
            HomeMicrophoneStatusView(microphone: model.microphoneSettings)
            if model.setupStatus.tone == .error && !model.isInputBusy {
                Label(model.setupStatusTitle + "，请先检查设置。", systemImage: "exclamationmark.circle")
                    .font(AppTypography.secondary)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            } else if model.usesManualPaste && !model.isInputBusy {
                Text("已选择手动粘贴，生成后按 ⌘V 粘贴。")
                    .font(AppTypography.secondary)
                    .foregroundStyle(.secondary)
            }
            if practiceExpanded {
                Divider()
                shortcutPractice
            }
        }
        .padding(16)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: practiceExpanded)
    }

    @ViewBuilder
    private var recordingActions: some View {
        Button("练习快捷键") { practiceExpanded.toggle() }
            .disabled(model.isInputBusy)
            .focused($practiceButtonFocused)
            .accessibilityValue(practiceExpanded ? "已展开" : "已收起")
            .accessibilityIdentifier("home-practice-shortcut")
        Button(model.homePrimaryActionTitle) { model.performHomePrimaryAction() }
            .buttonStyle(.borderedProminent)
            .disabled(model.homePrimaryActionDisabled)
            .accessibilityLabel(model.homePrimaryActionTitle)
    }

    private var shortcutPractice: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("试一次语音输入").font(AppTypography.primary.weight(.medium))
                Spacer()
                Button("收起") {
                    practiceExpanded = false
                    practiceButtonFocused = true
                }
                .buttonStyle(.plain)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("1. 把光标放到常用 App 的普通输入框。")
                Text(model.effectiveShortcutMode == .hold
                     ? "2. 按住 \(model.shortcutConfiguration.displayName)，看到“正在听”后说话。"
                     : "2. 按 \(model.shortcutConfiguration.displayName) 开始，看到“正在听”后说话。")
                Text(model.effectiveShortcutMode == .hold
                     ? "3. 松开完成。" + practiceDeliveryNote
                     : "3. 再按一次完成。" + practiceDeliveryNote)
            }
            .font(AppTypography.primary)
            .fixedSize(horizontal: false, vertical: true)
            Text("可以试着说：“请把明天下午的会议改到三点。”")
                .font(AppTypography.secondary)
                .foregroundStyle(.secondary)
            HStack {
                Button("快捷键没反应") { model.selectedPage = .input }
                    .disabled(model.isInputBusy)
                Spacer()
                Text("Esc 取消录音").font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("home-shortcut-guide")
    }

    private var practiceDeliveryNote: String {
        model.usesManualPaste ? "生成后按 ⌘V 手动粘贴。" : "文字会尝试输入到刚才的位置。"
    }

    private var permissionDescription: String {
        switch model.recorderState {
        case .starting: return "正在准备录音，可以取消。"
        case .recording:
            return model.effectiveShortcutMode == .hold ? "正在听，松开快捷键完成。" : "正在听，再按一次结束。"
        case .processing: return "正在处理，可以按 Esc 取消。"
        default:
            return model.effectiveShortcutMode == .hold
                ? "按住 \(model.shortcutConfiguration.displayName) 说话，松开完成。"
                : "按 \(model.shortcutConfiguration.displayName) 开始，再按一次完成。"
        }
    }

    private func copyVisibleResult() {
        resetCopyFeedback()
        model.copyRecentInputResult(useRaw: usingRawResult)
        copied = true
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            copied = false
            copyFeedbackTask = nil
        }
    }

    private func resetCopyFeedback() {
        copyFeedbackTask?.cancel()
        copyFeedbackTask = nil
        copied = false
    }
}

private struct HomeMicrophoneStatusView: View {
    @ObservedObject var microphone: MicrophoneSettingsModel

    var body: some View {
        Label(microphone.currentDeviceDescription, systemImage: "waveform")
            .font(AppTypography.secondary)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct ExpandableRecentInputText: View {
    let text: String
    @Binding var expanded: Bool
    @State private var fullHeight: CGFloat = 0
    @State private var collapsedHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            inputText
                .lineLimit(expanded ? nil : 6)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(
                            key: CollapsedInputHeight.self,
                            value: expanded ? nil : geometry.size.height
                        )
                    }
                }
                .background(alignment: .topLeading) {
                    inputText
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hidden()
                        .background {
                            GeometryReader { geometry in
                                Color.clear.preference(key: FullInputHeight.self, value: geometry.size.height)
                            }
                        }
                        .accessibilityHidden(true)
                }
                .padding(16)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))

            if expanded || fullHeight > collapsedHeight + 1 {
                Button(expanded ? "收起" : "展开全文") { expanded.toggle() }
                    .controlSize(.small)
                    .accessibilityValue(expanded ? "已展开" : "已收起")
            }
        }
        .onPreferenceChange(FullInputHeight.self) { fullHeight = $0 }
        .onPreferenceChange(CollapsedInputHeight.self) { if let height = $0 { collapsedHeight = height } }
    }

    private var inputText: some View {
        Text(text).font(AppTypography.primary).lineSpacing(6)
    }
}

private struct FullInputHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

private struct CollapsedInputHeight: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = nextValue() ?? value }
}
