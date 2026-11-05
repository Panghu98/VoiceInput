public enum SettingsPage: String, CaseIterable, Identifiable, Sendable {
    case models
    case input
    case system
    case about

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .models: "模型"
        case .input: "录音与输入"
        case .system: "系统"
        case .about: "关于"
        }
    }
}
