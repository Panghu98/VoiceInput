import SwiftUI
import VoiceInputCore

struct StatisticsView: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var explanationExpanded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("统计").font(AppTypography.pageTitle)
                    Spacer()
                    Text(Date.now, format: .dateTime.month().day().weekday())
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                DailyModelUsageView(snapshot: model.todayModelUsage, notice: model.todayModelUsageNotice)
                UsageHistoryChart(days: model.modelUsageHistory, notice: model.todayModelUsageNotice)
                DisclosureGroup("统计说明", isExpanded: $explanationExpanded) {
                    Text("按本机当天收到的用量累计，包含验证连接、取消或失败时已产生的消耗。ASR 使用服务返回的识别时长；LLM 使用服务返回的 token。未返回的用量不估算。统计从启用计量时开始，历史文字清理不影响用量，最终计费以服务商账单为准。")
                        .font(AppTypography.secondary).foregroundStyle(.secondary).padding(.top, 8)
                }.font(AppTypography.secondary)
            }
            .padding(.horizontal, WorkbenchLayout.horizontalPadding)
            .padding(.vertical, WorkbenchLayout.verticalPadding)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear { model.refreshDailyCharacterStatistics() }
        .accessibilityIdentifier("statistics-page")
    }

}

