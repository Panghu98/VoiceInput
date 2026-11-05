import AppKit
import SwiftUI
import VoiceInputCore

/// Production components rendered without launching the app or creating a window.
@main
struct RenderModelUsage {
    @MainActor
    static func main() throws {
        let destination = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        var asr = ModelUsageSummary(stage: .asr, modelID: ASRModel.doubaoSeedASRRealtime.rawValue)
        asr.requests = 6
        asr.audioSeconds = 138.6
        var llm = ModelUsageSummary(stage: .llm, modelID: RewriteModel.doubaoSeed20Mini.rawValue)
        llm.requests = 6
        llm.inputTokens = 9_214
        llm.outputTokens = 1_208
        llm.totalTokens = 10_422
        let known = DailyModelUsageSnapshot(models: [asr, llm])
        asr.unknownRequests = 2
        llm.unknownRequests = 1
        let partial = DailyModelUsageSnapshot(models: [asr, llm])
        asr = ModelUsageSummary(stage: .asr, modelID: "asr")
        asr.requests = 2
        asr.unknownRequests = 2
        llm = ModelUsageSummary(stage: .llm, modelID: "llm")
        llm.requests = 2
        llm.unknownRequests = 2
        let unknown = DailyModelUsageSnapshot(models: [asr, llm])
        let cases: [(String, DailyModelUsageSnapshot?, String?)] = [
            ("empty", .init(), nil), ("known", known, nil), ("partial", partial, nil),
            ("unknown", unknown, nil), ("unavailable", nil, "部分用量未能保存，今日统计不完整")
        ]
        var count = 0
        for (theme, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (name, snapshot, notice) in cases {
                let content = DailyModelUsageView(snapshot: snapshot, notice: notice)
                    .padding(20).frame(width: 740)
                    .background(Color(nsColor: .windowBackgroundColor))
                    .environment(\.colorScheme, scheme)
                try render(content, scheme: scheme, to: destination.appendingPathComponent("\(theme)-usage-\(name).png"))
                count += 1
            }
            for ready in [true, false] {
                let content = ConfigurationStatusFooter(ready: ready,
                    title: ready ? "配置完整" : "自动输入未授权",
                    detail: ready ? "全部就绪" : "请配置自动输入权限", canNavigate: !ready, isBusy: false, action: {})
                    .frame(width: 740).environment(\.colorScheme, scheme)
                try render(content, scheme: scheme, to: destination.appendingPathComponent("\(theme)-status-\(ready ? "ready" : "missing").png"))
                count += 1
            }
        }
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.date(from: DateComponents(year: 2026, month: 11, day: 5))!
        let days = ModelUsageDay.recentDates(through: today, calendar: calendar).enumerated().map { index, date in
            var a = ModelUsageSummary(stage: .llm, modelID: "doubao-seed-2-0-mini-260428")
            a.requests = 1; a.inputTokens = 700 + index * 23; a.outputTokens = 220 + index * 7
            a.totalTokens = a.inputTokens + a.outputTokens
            var b = ModelUsageSummary(stage: .llm, modelID: "qwen-plus")
            b.requests = 1; b.inputTokens = index > 30 ? index * 11 : 0; b.outputTokens = index > 30 ? index * 4 : 0
            b.totalTokens = b.inputTokens + b.outputTokens
            let snapshot = index % 14 == 0 ? DailyModelUsageSnapshot() : .init(models: [a, b])
            return ModelUsageDay(date: date, usage: snapshot, calendar: calendar)
        }
        for (theme, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for width in [660.0, 820.0] {
                let chart = UsageHistoryChart(days: days, notice: nil)
                    .padding(24).frame(width: width)
                    .background(Color(nsColor: .textBackgroundColor))
                    .environment(\.colorScheme, scheme)
                try render(chart, scheme: scheme, to: destination.appendingPathComponent("\(theme)-chart-\(Int(width)).png"))
                count += 1
            }
        }
        print("Rendered \(count) production component images at 2×; no window, ApplicationModel, microphone or cloud call.")
    }

    @MainActor
    static func render<V: View>(_ content: V, scheme: ColorScheme, to url: URL) throws {
        var data: Data?
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!
        appearance.performAsCurrentDrawingAppearance {
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            if let image = renderer.cgImage {
                data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
            }
        }
        guard let data else { throw NSError(domain: "ComponentRender", code: 1) }
        try data.write(to: url)
    }
}
