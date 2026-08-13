public enum MicrophonePermissionState: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unknown

    public var title: String {
        switch self {
        case .authorized: "麦克风可用"
        case .notDetermined: "需要麦克风权限"
        case .denied, .restricted, .unknown: "麦克风未授权"
        }
    }
}

public enum MicrophoneRecoveryAction: Equatable, Sendable {
    case requestPermission
    case openSystemSettings
    case startRecording
}

public enum MicrophoneGate {
    public static func canStartRecording(_ state: MicrophonePermissionState) -> Bool {
        state == .authorized
    }

    public static func action(for state: MicrophonePermissionState) -> MicrophoneRecoveryAction {
        switch state {
        case .authorized: .startRecording
        case .notDetermined: .requestPermission
        case .denied, .restricted, .unknown: .openSystemSettings
        }
    }
}

public enum SystemLaunchStatus: Equatable, Sendable {
    case enabled
    case notRegistered
    case requiresApproval
    case notFound
}

public enum LaunchAtLoginState: Equatable, Sendable {
    case enabled
    case disabled
    case requiresApproval
    case unavailable
    case failed(String)

    public static func map(_ status: SystemLaunchStatus) -> LaunchAtLoginState {
        switch status {
        case .enabled: .enabled
        case .notRegistered: .disabled
        case .requiresApproval: .requiresApproval
        case .notFound: .disabled
        }
    }

    public var isEnabled: Bool { self == .enabled }

    public var message: String {
        switch self {
        case .enabled: "已开启"
        case .disabled: "已关闭"
        case .requiresApproval: "需要在系统设置中确认"
        case .unavailable: "当前安装位置不支持开机自启"
        case .failed(let message): message
        }
    }
}
