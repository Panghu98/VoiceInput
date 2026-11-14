import SwiftUI
import VoiceInputCore

enum UsagePresentation {
    static func color(_ model: ModelUsageSummary) -> Color {
        switch model.modelID {
        case "volc.seedasr.sauc.duration": return Color(red: 0.26, green: 0.56, blue: 0.53)
        case "qwen3-asr-flash-realtime": return Color(red: 0.35, green: 0.54, blue: 0.75)
        case "paraformer-realtime-v2": return Color(red: 0.70, green: 0.49, blue: 0.34)
        case "fun-asr-realtime": return Color(red: 0.52, green: 0.43, blue: 0.70)
        case "doubao-seed-2-0-mini-260428": return Color(red: 0.49, green: 0.44, blue: 0.75)
        case "qwen-plus": return Color(red: 0.73, green: 0.52, blue: 0.26)
        case "qwen-flash": return Color(red: 0.69, green: 0.43, blue: 0.53)
        default: break
        }
        let hash = model.id.utf8.reduce(UInt64(14695981039346656037)) { ($0 ^ UInt64($1)) &* 1099511628211 }
        return Color(hue: Double(hash % 360) / 360, saturation: 0.43, brightness: 0.70)
    }
    static func duration(_ seconds: Double) -> String {
        if seconds < 60 { return seconds.formatted(.number.precision(.fractionLength(0...1))) + " 秒" }
        let minutes = floor(seconds / 60)
        return minutes.formatted(.number.precision(.fractionLength(0))) + " 分 "
            + (seconds - minutes * 60).formatted(.number.precision(.fractionLength(0...1))) + " 秒"
    }
    static func value(_ summary: ModelUsageSummary) -> String {
        guard summary.requests == 0 || summary.knownRequests > 0 else { return "未返回用量" }
        return summary.stage == .asr ? duration(summary.audioSeconds) : summary.totalTokens.formatted() + " token"
    }
}

struct DailyModelUsageView: View {
    let snapshot: DailyModelUsageSnapshot?
    let notice: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                usageColumn(.asr, title: "今日 ASR 识别时长")
                usageColumn(.llm, title: "今日 LLM 用量")
            }
            .fixedSize(horizontal: false, vertical: true)
            if let notice { Text(notice).font(AppTypography.secondary).foregroundStyle(.secondary) }
        }.accessibilityIdentifier("daily-model-usage")
    }

    private func usageColumn(_ stage: ModelUsageStage, title: String) -> some View {
        let summary = stage == .asr ? snapshot?.asr : snapshot?.llm
        return VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(AppTypography.secondary).foregroundStyle(.secondary)
                Text(summary.map(UsagePresentation.value) ?? "—")
                    .font(.system(size: 20, weight: .semibold)).monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let summary {
                if stage == .llm, summary.knownRequests > 0 {
                    Text("输入 \(summary.inputTokens.formatted()) · 输出 \(summary.outputTokens.formatted())")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                if summary.requests == 0 {
                    Text("今天暂无用量").font(AppTypography.secondary).foregroundStyle(.secondary)
                }
                ForEach((snapshot?.models ?? []).filter { $0.stage == stage }.sorted { $0.id < $1.id }) { model in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                            RoundedRectangle(cornerRadius: 2).fill(UsagePresentation.color(model))
                                .frame(width: 6, height: 6).accessibilityHidden(true)
                            Text(model.modelID).font(.system(size: 10, design: .monospaced))
                                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Text(UsagePresentation.value(model)).font(AppTypography.secondary).foregroundStyle(.secondary)
                            .fixedSize()
                    }.accessibilityElement(children: .combine)
                }
                if summary.unknownRequests > 0 {
                    Text("\(summary.unknownRequests) 次请求未返回用量，仅展示已知部分。")
                        .font(AppTypography.secondary).foregroundStyle(.secondary)
                }
            } else {
                Text("暂时无法读取").font(AppTypography.secondary).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(minHeight: 94, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.primary.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
    }
}
