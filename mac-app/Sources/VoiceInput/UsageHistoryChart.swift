import SwiftUI
import VoiceInputCore

struct UsageHistoryChart: View {
    let days: [ModelUsageDay]
    let notice: String?
    @State private var stage = ModelUsageStage.llm
    @State private var selectedID: String?
    private let plotHeight: CGFloat = 180

    private var selected: ModelUsageDay? { days.first { $0.id == selectedID } ?? days.last }
    private var models: [ModelUsageSummary] {
        var result: [String: ModelUsageSummary] = [:]
        for day in days {
            for item in day.usage.models where item.stage == stage { result[item.id] = item }
        }
        return result.values.sorted { $0.id < $1.id }
    }
    private var maximum: Double {
        let value = days.map { amount(summary($0)) }.max() ?? 0
        guard value > 0 else { return stage == .asr ? 60 : 1000 }
        let step = pow(10, floor(log10(value))) / 2
        return ceil(value / step) * step
    }
    private func summary(_ day: ModelUsageDay) -> ModelUsageSummary { stage == .asr ? day.usage.asr : day.usage.llm }
    private func amount(_ item: ModelUsageSummary) -> Double { stage == .asr ? item.audioSeconds : Double(item.totalTokens) }
    private func axisValue(_ value: Double) -> String {
        (value / (stage == .asr ? 60 : 1000)).formatted(.number.precision(.fractionLength(0...1)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("每日用量").font(AppTypography.sectionTitle)
                    Text("最近 3 个月" + rangeDescription)
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("用量类型", selection: $stage) {
                    Text("ASR 时长").tag(ModelUsageStage.asr)
                    Text("LLM token").tag(ModelUsageStage.llm)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 185)
            }
            if days.isEmpty {
                ContentUnavailableView("暂时无法读取用量", systemImage: "chart.bar", description: Text(notice ?? "重新打开统计页以刷新。"))
                    .frame(height: 170)
            } else {
                Text(stage == .asr ? "分钟" : "千 token").font(.system(size: 11)).foregroundStyle(.secondary)
                plot
                HStack {
                    Text(days.first!.date, format: .dateTime.month().day())
                    Spacer()
                    Text(days[days.count / 2].date, format: .dateTime.month().day())
                    Spacer()
                    Text(days.last!.date, format: .dateTime.month().day())
                }.font(.system(size: 10)).foregroundStyle(.secondary).padding(.leading, 38)
                if models.isEmpty {
                    Text("这段时间暂无用量").font(AppTypography.secondary).foregroundStyle(.secondary)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), alignment: .leading)], alignment: .leading, spacing: 8) {
                        ForEach(models) { item in modelLabel(item) }
                    }.padding(.leading, 38)
                }
                Divider()
                if let selected {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(selected.date, format: .dateTime.year().month().day())
                            Spacer()
                            Text("合计 " + UsagePresentation.value(summary(selected)))
                        }.font(AppTypography.secondary)
                        ScrollView(.horizontal) {
                            HStack(spacing: 16) {
                                ForEach(selected.usage.models.filter { $0.stage == stage }.sorted { $0.id < $1.id }) { item in
                                    HStack(spacing: 6) {
                                        modelLabel(item)
                                        Text(UsagePresentation.value(item)).font(AppTypography.secondary).monospacedDigit()
                                    }.fixedSize(horizontal: true, vertical: false)
                                }
                            }
                        }.scrollIndicators(.hidden)
                            .frame(height: selected.usage.models.contains(where: { $0.stage == stage }) ? 22 : 0)
                        if summary(selected).unknownRequests > 0 {
                            Text("\(summary(selected).unknownRequests) 次请求未返回用量，仅展示已知部分。")
                                .font(AppTypography.secondary).foregroundStyle(.secondary)
                        }
                    }.accessibilityIdentifier("usage-day-detail")
                }
            }
        }
        .padding(14)
        .background(Color.primary.opacity(0.025), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.08)))
    }

    private var rangeDescription: String {
        guard let first = days.first, let last = days.last else { return "" }
        return " · " + first.date.formatted(.dateTime.year().month().day()) + " 至 " + last.date.formatted(.dateTime.year().month().day())
    }

    private var plot: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack {
                Text(axisValue(maximum))
                Spacer()
                Text(axisValue(maximum / 2))
                Spacer()
                Text("0")
            }.font(.system(size: 10)).foregroundStyle(.secondary).frame(width: 30, height: plotHeight, alignment: .trailing)
            GeometryReader { geometry in
                let height = geometry.size.height
                HStack(alignment: .bottom, spacing: 2) {
                    ForEach(days) { day in
                        UsageDayBar(day: day, stage: stage, maximum: maximum, height: height,
                                    selected: selected?.id == day.id) { selectedID = day.id }
                    }
                }
                .background(alignment: .top) { Divider() }
                .background(alignment: .center) { Divider() }
                .background(alignment: .bottom) { Divider() }
            }.frame(height: plotHeight)
        }
        .focusable()
        .onMoveCommand { direction in
            if direction == .left { selectOffset(-1) }
            if direction == .right { selectOffset(1) }
        }
        .onKeyPress(keys: [.home, .end]) { key in
            selectedID = key.key == .home ? days.first?.id : days.last?.id
            return .handled
        }
        .accessibilityLabel("每日用量柱状图")
        .accessibilityHint("左右方向键切换日期，Home 和 End 跳到首日与今日")
    }

    private func modelLabel(_ item: ModelUsageSummary) -> some View {
        HStack(alignment: .top, spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(UsagePresentation.color(item))
                .frame(width: 7, height: 7).padding(.top, 3).accessibilityHidden(true)
            Text(item.modelID).font(.system(size: 10, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.accessibilityElement(children: .combine)
    }

    private func selectOffset(_ offset: Int) {
        guard !days.isEmpty else { return }
        let index = days.firstIndex { $0.id == selected?.id } ?? days.count - 1
        selectedID = days[min(days.count - 1, max(0, index + offset))].id
    }
}

private struct UsageDayBar: View {
    let day: ModelUsageDay
    let stage: ModelUsageStage
    let maximum: Double
    let height: CGFloat
    let selected: Bool
    let onSelect: () -> Void

    private var summary: ModelUsageSummary { stage == .asr ? day.usage.asr : day.usage.llm }
    private func amount(_ item: ModelUsageSummary) -> Double {
        stage == .asr ? item.audioSeconds : Double(item.totalTokens)
    }
    private var segments: [ModelUsageSummary] {
        day.usage.models.filter { $0.stage == stage && amount($0) > 0 }.sorted { $0.id > $1.id }
    }
    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ForEach(segments) { item in
                    Rectangle().fill(UsagePresentation.color(item))
                        .frame(height: height * amount(item) / maximum)
                }
                if amount(summary) == 0 {
                    Rectangle().fill(Color.secondary.opacity(0.18)).frame(height: 1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(selected ? Color.primary.opacity(0.055) : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(day.id + " · " + UsagePresentation.value(summary))
        .accessibilityLabel(day.id + "，" + UsagePresentation.value(summary))
        .accessibilityIdentifier("usage-day-" + day.id)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
