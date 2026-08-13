public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case models
    case input
    case privacy
    case system

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .models: "模型"
        case .input: "录音与输入"
        case .privacy: "数据与隐私"
        case .system: "系统"
        }
    }
}
