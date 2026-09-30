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

final class ApplicationRelaunchClient {
    func relaunchCurrentApplication(completion: @escaping (Result<Void, Error>) -> Void) {
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app",
              FileManager.default.isExecutableFile(atPath: Bundle.main.executablePath ?? "") else {
            completion(.failure(ApplicationRelaunchError.invalidApplicationBundle))
            return
        }

        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        helper.arguments = [
            "-c",
            "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.1; done; exec /usr/bin/open \"$2\"",
            "voiceinput-relaunch",
            String(ProcessInfo.processInfo.processIdentifier),
            bundleURL.path,
        ]
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        do {
            try helper.run()
            completion(.success(()))
        } catch {
            completion(.failure(error))
        }
    }
}

private enum ApplicationRelaunchError: LocalizedError {
    case invalidApplicationBundle

    var errorDescription: String? {
        "当前应用包不可重新启动"
    }
}
