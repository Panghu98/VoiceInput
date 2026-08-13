import AppKit
import AVFoundation
import ServiceManagement
import VoiceInputCore

final class MicrophonePermissionClient {
    func currentState() -> MicrophonePermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .notDetermined: .notDetermined
        case .authorized: .authorized
        case .denied: .denied
        case .restricted: .restricted
        @unknown default: .unknown
        }
    }

    func requestAccess(completion: @escaping (MicrophonePermissionState) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
            DispatchQueue.main.async {
                completion(self?.currentState() ?? .unknown)
            }
        }
    }

    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone") else { return }
        NSWorkspace.shared.open(url)
    }
}

final class LaunchAtLoginClient {
    func currentState() -> LaunchAtLoginState {
        LaunchAtLoginState.map(systemStatus(SMAppService.mainApp.status))
    }

    func setEnabled(_ enabled: Bool) -> LaunchAtLoginState {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            return currentState()
        } catch {
            let actualState = currentState()
            if actualState == .requiresApproval { return actualState }
            return .failed("操作失败：\(error.localizedDescription)")
        }
    }

    func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    private func systemStatus(_ status: SMAppService.Status) -> SystemLaunchStatus {
        switch status {
        case .enabled: .enabled
        case .notRegistered: .notRegistered
        case .requiresApproval: .requiresApproval
        case .notFound: .notFound
        @unknown default: .notFound
        }
    }
}

