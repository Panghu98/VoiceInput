# 技术范围

复用 SwiftUI 视图、ApplicationModel 和已有 store，不新增服务或模型协议。新增可选 `InputHistoryEntry.writingMode`，旧 JSON 缺字段自动解码为 nil；历史文件版本仍为 1，旧应用忽略新字段。SpeechResultFactory 写入生成时模式。筛选逻辑置于核心模块，便于验证旧记录、模式及搜索组合。

词典沿用 ProductPreferencesStore 和 ApplicationModel 的去重与保存路径。统计沿用用量聚合和日期范围，布局变化不重写账本。尺寸与边距集中在 WorkbenchLayout，录音浮窗保持原有尺寸与行为。

云端请求、音频捕获、自动输入协议均未变更。模型保存/验证/导入导出控件连接原有方法，不伪造在线结果。保留现有显式 API Key 安全输入。
