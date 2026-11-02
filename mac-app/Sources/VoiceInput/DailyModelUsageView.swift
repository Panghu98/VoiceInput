import SwiftUI
import VoiceInputCore

struct DailyModelUsageView: View {
    let snapshot: DailyModelUsageSnapshot?
    let notice: String?
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 0) {
                    usageColumn(title: "今日 ASR 识别时长", summary: snapshot?.asr)
                    Divider()
                    usageColumn(title: "今日 LLM 用量", summary: snapshot?.llm)
                }
                .fixedSize(horizontal: false, vertical: true)
                Divider()
                DisclosureGroup("模型明细与统计说明", isExpanded: $expanded) {
                    VStack(alignment: .leading, spacing: 10) {
                        if let snapshot {
                            ForEach(snapshot.models.sorted(by: { $0.id < $1.id })) { model in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(modelName(model)).font(AppTypography.primary)
                                    Text(detail(model)).foregroundStyle(.secondary)
                                }
                                .accessibilityElement(children: .combine)
                            }
                        }
                        Text("按本机当天收到的用量累计，从本版启用后开始统计，包含验证连接。ASR 使用服务返回的识别时长；LLM 使用服务返回的 token。取消或输入失败也可能产生消耗。未返回用量的请求不估算，最终计费以服务商账单为准。")
                            .foregroundStyle(.secondary)
                    }
                    .font(AppTypography.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .font(AppTypography.secondary)
                .padding(12)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(nsColor: .separatorColor)))
            if let notice {
                Text(notice).font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
        .accessibilityIdentifier("daily-model-usage")
    }

    private func usageColumn(title: String, summary: ModelUsageSummary?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(AppTypography.primary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(value(summary)).font(.system(size: 28)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.65)
                if let summary, summary.stage == .llm, summary.requests == 0 || summary.knownRequests > 0 {
                    Text("tokens").font(AppTypography.secondary).foregroundStyle(.secondary)
                }
            }
            Text(summary.map { detail($0, overview: true) } ?? "暂时无法读取")
                .font(AppTypography.secondary).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .accessibilityElement(children: .combine)
    }

    private func value(_ summary: ModelUsageSummary?) -> String {
        guard let summary else { return "—" }
        guard summary.requests == 0 || summary.knownRequests > 0 else { return "未返回" }
        return summary.stage == .llm ? summary.totalTokens.formatted() : duration(summary.audioSeconds)
    }

    private func detail(_ summary: ModelUsageSummary, overview: Bool = false) -> String {
        let unknown = summary.unknownRequests > 0 ? "\n\(summary.unknownRequests) 次未返回用量，仅展示已知部分" : ""
        guard summary.requests == 0 || summary.knownRequests > 0 else {
            return "\(summary.requests) 次请求未返回用量"
        }
        if summary.stage == .asr {
            return (overview ? "按识别时长计量" : "识别 \(duration(summary.audioSeconds)) · 无 token 计量") + unknown
        }
        let total = overview ? "" : " · 合计 \(summary.totalTokens.formatted())"
        return "输入 \(summary.inputTokens.formatted()) · 输出 \(summary.outputTokens.formatted())" + total + unknown
    }

    private func duration(_ seconds: Double) -> String {
        if seconds < 60 { return seconds.formatted(.number.precision(.fractionLength(0...1))) + " 秒" }
        return (seconds / 60).formatted(.number.precision(.fractionLength(0...1))) + " 分钟"
    }

    private func modelName(_ summary: ModelUsageSummary) -> String {
        if summary.stage == .asr {
            return "ASR · " + (ASRModel(rawValue: summary.modelID)?.displayName ?? summary.modelID)
        }
        return "LLM · " + (RewriteModel(rawValue: summary.modelID)?.displayName ?? summary.modelID)
    }
}
