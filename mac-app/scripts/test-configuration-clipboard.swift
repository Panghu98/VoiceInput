import AppKit
import Foundation

@main
struct ConfigurationClipboardIntegrationTest {
    static func main() {
        let start = Date()
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        let fixture = """
        {
          "version": 1,
          "asr": {"model": "qwen3-asr-flash-realtime", "baseURL": "wss://example.invalid/asr", "apiKey": "synthetic-only"},
          "rewrite": {"model": "qwen-plus", "baseURL": "https://example.invalid/rewrite", "apiKey": "synthetic-only", "systemPrompt": "保留原意。\\n第二行测试。"}
        }
        """
        let validJSON = (try? JSONSerialization.jsonObject(with: Data(fixture.utf8))) != nil
        let copied = ModelConfigurationClipboard.copyJSON(fixture, to: pasteboard)
        let readBack = pasteboard.string(forType: .string)
        let matches = readBack.map { Data($0.utf8) == Data(fixture.utf8) } ?? false
        let replacement = "{\"version\":1}"
        let replaced = ModelConfigurationClipboard.copyJSON(replacement, to: pasteboard)
            && pasteboard.string(forType: .string) == replacement
        let passed = validJSON && copied && matches && replaced
        let elapsed = Int(Date().timeIntervalSince(start) * 1_000)
        print("配置剪贴板集成：\(passed ? "通过" : "失败")；真实独立剪贴板，未访问通用剪贴板；复制=\(copied)，UTF-8 一致=\(matches)，覆盖旧值=\(replaced)，耗时=\(elapsed)ms")
        if !passed { exit(1) }
    }
}
