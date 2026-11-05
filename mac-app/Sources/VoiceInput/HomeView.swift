import SwiftUI
import VoiceInputCore

struct HomeView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var usingRawResult = false
    @State private var resultExpanded = false
    @State private var copied = false
    @State private var copyFeedbackTask: Task<Void, Never>?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("把想法，变成文字。").font(.system(size: 34, weight: .semibold))
                    Text("随时开始说，声流会整理好你的表达。")
                        .font(AppTypography.primary).foregroundStyle(.secondary)
                }
                HStack(alignment: .top, spacing: 26) {
                    VStack(alignment: .leading, spacing: 26) {
                        voiceCard
                        writingModes
                        recentInput
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    todayOverview.frame(width: 190)
                }
                HStack {
                    Spacer()
                    Button("版本 " + ApplicationVersion(infoDictionary: Bundle.main.infoDictionary).displayName) {
                        model.showSettings(.about)
                    }
                    .buttonStyle(.plain).font(AppTypography.secondary).foregroundStyle(.secondary)
                }
            }
            .padding(34)
            .frame(maxWidth: 1080, alignment: .topLeading)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onChange(of: model.lastInput) { _, _ in
            usingRawResult = false; resultExpanded = false; resetCopyFeedback()
        }
        .onDisappear { resetCopyFeedback() }
        .accessibilityIdentifier("home-page")
    }

    private var voiceCard: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("语音输入").font(AppTypography.sectionTitle)
                Spacer()
                Text(model.shortcutConfiguration.displayName)
                    .font(.system(size: 18, weight: .medium))
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
            }
            Text(model.effectiveShortcutMode == .hold
                 ? "按住 \(model.shortcutConfiguration.displayName) 开始说话，松开完成。"
                 : "按 \(model.shortcutConfiguration.displayName) 开始，再按一次完成。")
                .font(AppTypography.primary).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Circle().fill(model.configurationIssues.isEmpty ? Color.green : .red)
                    .frame(width: 6, height: 6).accessibilityHidden(true)
                Text(model.isInputBusy ? "输入进行中" : model.configurationIssues.isEmpty ? "已经就绪" : model.setupStatusTitle)
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button("快捷键设置") { model.showSettings(.input) }
                    .controlSize(.small)
            }
        }
        .padding(22)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.primary.opacity(0.08)))
    }

    private var writingModes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("输出模式").font(AppTypography.sectionTitle)
            Picker("输出模式", selection: Binding(
                get: { model.productPreferences.writingMode },
                set: { model.selectWritingMode($0) }
            )) {
                Text("原声转写").tag(WritingMode.verbatim)
                Text("轻量改写").tag(WritingMode.rewrite)
            }
            .pickerStyle(.segmented).labelsHidden().disabled(model.isInputBusy)
            .accessibilityLabel("输出模式")
            if model.productPreferences.writingMode == .rewrite && !model.hasRewriteAPIKey {
                Button("配置轻量改写") { model.showSettings(.models) }
                    .buttonStyle(.plain).font(AppTypography.secondary)
            }
        }
    }

    private var todayOverview: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("今日概览").font(AppTypography.primary).foregroundStyle(.secondary)
            metric("今日输入", value: model.todayStatistics?.totalCharacters.formatted() ?? "—", unit: "字")
            metric("平均输入速度", value: averageSpeed, unit: "字/分钟")
            Button("查看用量统计") { model.selectedPage = .statistics }
                .buttonStyle(.plain).font(AppTypography.secondary).foregroundStyle(.secondary)
            if let notice = model.todayStatisticsNotice {
                Text(notice).font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 16))
        .help("按本机今天完成的最终文字统计；速度为有录音时长的字数除以录音分钟。")
    }

    private var averageSpeed: String {
        model.todayStatistics?.averageCharactersPerMinute?.rounded().formatted(.number.precision(.fractionLength(0))) ?? "—"
    }

    private func metric(_ title: String, value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(AppTypography.secondary).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(value).font(.system(size: 27, weight: .medium)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }.accessibilityElement(children: .combine)
    }

    private var recentInput: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("最近一次输入").font(AppTypography.sectionTitle)
            Divider()
            if let result = model.lastInput {
                ExpandableRecentInputText(text: usingRawResult ? result.rawText : result.rewrittenText, expanded: $resultExpanded)
                    .id(result.id)
                HStack(spacing: 10) {
                    Text(result.timestamp, format: .dateTime.month().day().hour().minute())
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                    Spacer()
                    Button(usingRawResult ? "最终结果" : "对照原声") {
                        usingRawResult.toggle(); resultExpanded = false; resetCopyFeedback()
                    }.buttonStyle(.plain).font(AppTypography.secondary)
                    Button(copied ? "已复制" : "复制") {
                        model.copyRecentInputResult(useRaw: usingRawResult)
                        resetCopyFeedback(); copied = true
                        copyFeedbackTask = Task { @MainActor in
                            try? await Task.sleep(for: .seconds(1.5))
                            guard !Task.isCancelled else { return }
                            copied = false
                        }
                    }.buttonStyle(.plain).font(AppTypography.secondary)
                }
            } else {
                Text("完成语音输入后，结果会显示在这里。")
                    .font(AppTypography.primary).foregroundStyle(.secondary).padding(.vertical, 16)
            }
            Divider()
            HStack {
                Text(model.productPreferences.historyEnabled ? "历史记录只保存在本机" : "最近结果仅本次会话可见")
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
                Spacer()
                Button("查看历史") { model.selectedPage = .history }
                    .buttonStyle(.plain).font(AppTypography.secondary)
            }
        }
    }

    private func resetCopyFeedback() {
        copyFeedbackTask?.cancel(); copyFeedbackTask = nil; copied = false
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
