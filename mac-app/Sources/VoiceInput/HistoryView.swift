import SwiftUI
import VoiceInputCore

struct HistoryView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var search = ""
    @State private var expanded: Set<UUID> = []

    private var entries: [LastInputResult] {
        model.historyEntries.filter { search.isEmpty || $0.rewrittenText.localizedCaseInsensitiveContains(search) || $0.rawText.localizedCaseInsensitiveContains(search) }
    }
    private var dates: [Date] {
        Set(entries.map { Calendar.autoupdatingCurrent.startOfDay(for: $0.timestamp) }).sorted(by: >)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text("历史记录").font(AppTypography.pageTitle)
                    Spacer()
                    Button("保留 \(model.productPreferences.historyRetention.title) · 更改") {
                        model.showSettings(.system)
                    }.buttonStyle(.plain).font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                TextField("搜索历史记录", text: $search)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("搜索历史记录")
                if !model.productPreferences.historyEnabled {
                    HStack {
                        Text("历史保存已关闭，最近结果仅本次会话可见。").foregroundStyle(.secondary)
                        Spacer()
                        Button("设置") { model.showSettings(.system) }
                    }.font(AppTypography.secondary)
                }
                if let notice = model.historyNotice { Text(notice).foregroundStyle(.red) }
                if entries.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "还没有输入记录" : "没有匹配的记录", systemImage: "clock.arrow.circlepath", description: Text(search.isEmpty ? "完成语音输入后，可在这里查看结果。" : "试试其他关键词。"))
                        .frame(maxWidth: .infinity, minHeight: 260)
                } else {
                    ForEach(dates, id: \.self) { date in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(dayTitle(date)).font(AppTypography.sectionTitle).padding(.bottom, 14)
                            ForEach(entries.filter { Calendar.autoupdatingCurrent.isDate($0.timestamp, inSameDayAs: date) }) { entry in
                                row(entry)
                                Divider()
                            }
                        }
                    }
                }
            }
            .padding(34)
            .frame(maxWidth: 1050, alignment: .leading).frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { model.pruneHistory() }
        .accessibilityIdentifier("history-page")
    }

    private func row(_ entry: LastInputResult) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.rewrittenText).font(AppTypography.primary).lineSpacing(5)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                Text(entry.timestamp, format: .dateTime.hour().minute()).monospacedDigit()
                    .accessibilityLabel(entry.timestamp.formatted(date: .complete, time: .shortened))
                Spacer()
                Button(expanded.contains(entry.id) ? "收起原声" : "对照原声") {
                    if expanded.contains(entry.id) { expanded.remove(entry.id) } else { expanded.insert(entry.id) }
                }.buttonStyle(.plain)
                Button("复制") { model.copyHistoryEntry(entry) }.buttonStyle(.plain)
                    .accessibilityLabel("复制 \(entry.timestamp.formatted(date: .abbreviated, time: .shortened)) 的结果")
            }.font(AppTypography.secondary).foregroundStyle(.secondary)
            if expanded.contains(entry.id) {
                Text(entry.rawText).font(AppTypography.primary).foregroundStyle(.secondary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14).background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 8))
                Button("复制原声") { model.copyHistoryEntry(entry, raw: true) }
                    .controlSize(.small)
            }
        }.padding(.vertical, 18)
    }

    private func dayTitle(_ date: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        let prefix = calendar.isDateInToday(date) ? "今天 · " : calendar.isDateInYesterday(date) ? "昨天 · " : ""
        return prefix + date.formatted(.dateTime.year().month().day())
    }
}
