import AppKit
import SwiftUI
import VoiceInputCore

/// Renders production views in memory only. No window, key listener, recording or network request.
@main
struct RenderCompactWorkbench {
    @MainActor
    static func main() throws {
        let destination = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("voiceinput-workbench-\(UUID())")
        let suite = "com.panghu.voiceinput.qa.workbench-\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        defaults.set(true, forKey: OnboardingPreferencesStore.completedKey)
        let preferences = ProductPreferencesStore(defaults: defaults)
        var values = preferences.load()
        values.dictionaryWords = ["VoiceInput", "OpenAI", "MacBook Pro"]
        preferences.save(values)
        let configStore = LocalModelConfigurationStore(fileURL: root.appendingPathComponent("models.json"))
        var config = LocalModelConfiguration.default
        config.asr.model = .doubaoSeedASRRealtime
        config.asr.baseURL = config.asr.model.defaultBaseURL
        config.asr.apiKey = "synthetic-asr"
        config.rewrite.model = .doubaoSeed20Mini
        config.rewrite.baseURL = config.rewrite.model.defaultBaseURL
        config.rewrite.apiKey = "synthetic-llm"
        config.rewrite.systemPrompt = RewritePromptConfiguration.defaultText
        try configStore.save(config)
        let history = LocalInputHistoryStore(fileURL: root.appendingPathComponent("history.json"))
        try history.append(.init(rewrittenText: "今天下午三点开会。", rawText: "嗯，今天下午三点，三点开会。", removedTokens: ["嗯"], writingMode: .rewrite))
        try history.append(.init(timestamp: Date().addingTimeInterval(-60), rewrittenText: "测试原声输入。", rawText: "测试原声输入。", removedTokens: [], writingMode: .verbatim))
        try history.append(.init(timestamp: Date().addingTimeInterval(-120), rewrittenText: "旧记录仍可查看。", rawText: "嗯，旧记录仍可查看。", removedTokens: []))
        let statistics = LocalDailyCharacterStatisticsStore(fileURL: root.appendingPathComponent("statistics.json"))
        try statistics.record(characterCount: 1248, audioDurationSeconds: 402)
        let usage = LocalDailyModelUsageStore(fileURL: root.appendingPathComponent("usage.json"))
        for (index, date) in ModelUsageDay.recentDates(through: Date()).enumerated() {
            guard index % 13 != 0 || Calendar.current.isDateInToday(date) else { continue }
            try usage.record(stage: .asr, modelID: config.asr.model.rawValue, audioSeconds: Double(80 + index * 4), at: date)
            try usage.record(stage: .llm, modelID: config.rewrite.model.rawValue,
                tokens: .init(input: 1000 + index * 10, output: 300 + index * 2, total: 1300 + index * 12), at: date)
        }
        func makeModel() -> ApplicationModel {
            ApplicationModel(localModelStore: configStore, historyStore: history,
            statisticsStore: statistics, modelUsageStore: usage, preferenceStore: preferences,
            onboardingStore: .init(defaults: defaults), shortcutStore: .init(defaults: defaults),
            diagnosticLog: .init(fileURL: root.appendingPathComponent("diagnostic.log")), startsSystemMonitoring: false)
        }
        let model = makeModel()
        defer { model.prepareForTermination() }
        var results: [[String: Any]] = []
        for (theme, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for page in [AppPage.home, .statistics, .dictionary, .history] {
                model.selectedPage = page
                results.append(try render(ContentView().environmentObject(model),
                    size: .init(width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight), scheme: scheme,
                    to: destination.appendingPathComponent("\(theme)-\(page.rawValue).png")))
            }
            for page in SettingsPage.allCases {
                model.showSettings(page)
                results.append(try render(SettingsPanelView().environmentObject(model),
                    size: .init(width: WorkbenchLayout.settingsWidth, height: WorkbenchLayout.settingsHeight), scheme: scheme,
                    to: destination.appendingPathComponent("\(theme)-settings-\(page.rawValue).png")))
                model.closeSettings()
            }
        }
        // Taller content-only captures expose controls below the default scroll viewport.
        // These are not evidence that the real installed window can be scrolled.
        results.append(try render(StatisticsView().environmentObject(model),
            size: .init(width: WorkbenchLayout.mainWidth - WorkbenchLayout.sidebarWidth, height: 680), scheme: .light,
            to: destination.appendingPathComponent("full-statistics-content.png")))
        results.append(try render(SettingsView(page: .input, showsStatusFooter: false).environmentObject(model),
            size: .init(width: WorkbenchLayout.settingsWidth - WorkbenchLayout.settingsSidebarWidth, height: 620), scheme: .light,
            to: destination.appendingPathComponent("full-input-content.png")))
        // Long and empty fixtures use only this run's temporary stores.
        values.dictionaryWords.append(String(repeating: "LongProductName", count: 8))
        preferences.save(values)
        try history.append(.init(timestamp: Date().addingTimeInterval(1),
            rewrittenText: String(repeating: "长内容需要可以展开阅读，不能丢失数字和否定。", count: 50),
            rawText: String(repeating: "这是原声对照测试。", count: 100), removedTokens: [], writingMode: .rewrite))
        let longModel = makeModel()
        defer { longModel.prepareForTermination() }
        for page in [AppPage.home, .dictionary, .history] {
            longModel.selectedPage = page
            results.append(try render(ContentView().environmentObject(longModel),
                size: .init(width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight), scheme: .light,
                to: destination.appendingPathComponent("long-\(page.rawValue).png")))
        }
        try history.removeAll()
        values.dictionaryWords = []
        preferences.save(values)
        try FileManager.default.removeItem(at: usage.fileURL)
        try FileManager.default.removeItem(at: statistics.fileURL)
        let emptyModel = makeModel()
        defer { emptyModel.prepareForTermination() }
        for page in [AppPage.home, .statistics, .dictionary, .history] {
            emptyModel.selectedPage = page
            results.append(try render(ContentView().environmentObject(emptyModel),
                size: .init(width: WorkbenchLayout.mainWidth, height: WorkbenchLayout.mainHeight), scheme: .light,
                to: destination.appendingPathComponent("empty-\(page.rawValue).png")))
        }
        try JSONSerialization.data(withJSONObject: results, options: [.prettyPrinted, .sortedKeys])
            .write(to: destination.appendingPathComponent("layout.json"))
        print("已离屏渲染 \(results.count) 个原生页面。未创建窗口，未注册全局快捷键，未采音或请求云端。")
    }

    @MainActor
    static func render<V: View>(_ view: V, size: NSSize, scheme: ColorScheme, to url: URL) throws -> [String: Any] {
        let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)!
        let host = NSHostingView(rootView: view.font(AppTypography.primary).environment(\.colorScheme, scheme))
        host.appearance = appearance
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        var bitmap: NSBitmapImageRep?
        appearance.performAsCurrentDrawingAppearance {
            bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)
            if let bitmap { host.cacheDisplay(in: host.bounds, to: bitmap) }
        }
        guard let data = bitmap?.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "render", code: 1)
        }
        try data.write(to: url)
        var scrolls: [[String: Any]] = []
        func inspect(_ view: NSView) {
            if let scroll = view as? NSScrollView, let document = scroll.documentView {
                scrolls.append(["visibleHeight": scroll.contentView.bounds.height,
                                "contentHeight": document.frame.height,
                                "visibleWidth": scroll.contentView.bounds.width,
                                "contentWidth": document.frame.width])
            }
            for child in view.subviews { inspect(child) }
        }
        inspect(host)
        return ["file": url.lastPathComponent, "width": size.width, "height": size.height, "scrolls": scrolls,
                "offscreenOnly": true, "scrollGeometryReliable": false]
    }
}
