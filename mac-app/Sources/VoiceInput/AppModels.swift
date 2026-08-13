import Foundation
import VoiceInputCore

typealias LastInputResult = InputHistoryEntry

extension InputHistoryEntry {
    static var demo: InputHistoryEntry {
        InputHistoryEntry(
            rewrittenText: "我们先调研 AutoGLM、微信输入法和 Typeless，再完成一版 macOS 语音输入产品设计。首版优先接入云端模型，支持轻量改写和口头填充词清理，同时尽量保留原意。UI 采用 Superwhisper 式 macOS 原生交互，但不复制品牌元素。",
            rawText: "嗯，我们先去调研一下 AutoGLM、微信输入法和 Typeless，然后呢，再去完成一版 macOS 语音输入法的产品设计。首版的话，先去支持云端模型，功能上支持轻量改写和一些口头填充词的清理，但是呢，还是要尽量保留原意。OK，开始设计原型稿，然后这个 UI 风格的话，我比较喜欢 Superwhisper，在交互风格上就尽量参考这个。第三种。",
            removedTokens: ["嗯", "然后呢", "一些", "但是呢"]
        )
    }

    static var qaCompletion: InputHistoryEntry {
        InputHistoryEntry(
            rewrittenText: "历史修复验收：这条最终输入已经进入历史记录。",
            rawText: "嗯，历史修复验收，这条最终输入已经进入历史记录。",
            removedTokens: ["嗯"]
        )
    }
}
