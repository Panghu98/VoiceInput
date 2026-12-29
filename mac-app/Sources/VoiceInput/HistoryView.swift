import SwiftUI
import VoiceInputCore

struct HistoryView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var search = ""
    @State private var filter = InputHistoryFilter.all
    @State private var expanded: Set<UUID> = []

    private var entries: [LastInputResult] {
        filter.entries(in: model.historyEntries, matching: search)
    }
    private var dates: [Date] {
        Set(entries.map { Calendar.autoupdatingCurrent.startOfDay(for: $0.timestamp) }).sorted(by: >)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("历史记录").font(AppTypography.pageTitle)
                Spacer()
                Button("保留 \(model.productPreferences.historyRetention.title) · 更改") {
                    model.showSettings(.system)
                }.buttonStyle(.plain).font(AppTypography.secondary).foregroundStyle(.secondary)
            }
            HStack(spacing: 12) {
                TextField("搜索历史记录", text: $search)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("搜索历史记录")
                Picker("筛选输出模式", selection: $filter) {
                    ForEach(InputHistoryFilter.allCases) { Text($0.title).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 232)
                    .accessibilityLabel("筛选输出模式")
            }
            if !model.productPreferences.historyEnabled {
                HStack {
                    Text("历史保存已关闭，最近结果仅本次会话可见。").foregroundStyle(.secondary)
                    Spacer()
                    Button("设置") { model.showSettings(.system) }
                }.font(AppTypography.secondary)
            }
            if let notice = model.historyNotice { Text(notice).font(AppTypography.secondary).foregroundStyle(.red) }
            if entries.isEmpty {
                ContentUnavailableView(model.historyEntries.isEmpty ? "还没有输入记录" : "没有匹配的记录",
                    systemImage: "clock.arrow.circlepath",
                    description: Text(model.historyEntries.isEmpty ? "完成语音输入后，可在这里查看结果。" : "试试其他关键词，或选择全部模式。"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        ForEach(dates, id: \.self) { date in
                            Section {
                                ForEach(entries.filter { Calendar.autoupdatingCurrent.isDate($0.timestamp, inSameDayAs: date) }) { entry in
                                    row(entry)
                                }
                            } header: {
                                Text(dayTitle(date)).font(AppTypography.secondary).foregroundStyle(.secondary)
                                    .padding(.top, 2)
                            }
                        }
                    }
                }
            }
            if model.historyEntries.contains(where: { $0.writingMode == nil }) {
                Text("旧记录未保存输出模式，可在“全部”中查看。")
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, WorkbenchLayout.horizontalPadding)
        .padding(.vertical, WorkbenchLayout.verticalPadding)
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { model.pruneHistory() }
        .accessibilityIdentifier("history-page")
    }

    private func row(_ entry: LastInputResult) -> some View {
        let isExpanded = expanded.contains(entry.id)
        return WorkbenchCard {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 10) {
                    Text(entry.timestamp, format: .dateTime.hour().minute()).monospacedDigit()
                        .accessibilityLabel(entry.timestamp.formatted(date: .complete, time: .shortened))
                    Text(entry.writingMode?.displayName ?? "旧记录 · 模式未记录")
                    Spacer()
                    Button(isExpanded ? "收起" : "展开全文") {
                        if isExpanded { expanded.remove(entry.id) } else { expanded.insert(entry.id) }
                    }.accessibilityValue(isExpanded ? "已展开" : "已收起")
                    Button("复制") { model.copyHistoryEntry(entry) }
                        .accessibilityLabel("复制 \(entry.timestamp.formatted(date: .abbreviated, time: .shortened)) 的结果")
                }.font(AppTypography.secondary).foregroundStyle(.secondary).buttonStyle(.plain)
                Text(entry.rewrittenText).font(AppTypography.primary)
                    .lineLimit(isExpanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: 6) {
                    Text("原声：")
                    Text(entry.rawText).lineLimit(isExpanded ? nil : 1)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isExpanded {
                        Button("复制原声") { model.copyHistoryEntry(entry, raw: true) }.buttonStyle(.plain)
                    }
                }.font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
    }

    private func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let prefix = calendar.isDateInToday(date) ? "今天 · " : calendar.isDateInYesterday(date) ? "昨天 · " : ""
        return prefix + date.formatted(.dateTime.year().month().day())
    }
}
