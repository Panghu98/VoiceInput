import Foundation

@main
struct MicrophoneDeviceChecks {
    static func main() throws {
        let started = Date()
        let first = try MicrophoneDevices.snapshot()
        precondition(Set(first.devices.map(\.id)).count == first.devices.count, "设备 UID 必须唯一")
        precondition(first.devices.allSatisfy { !$0.id.isEmpty && !$0.name.isEmpty && $0.audioDeviceID != 0 })
        let defaultDevice = first.resolve(nil)
        precondition(defaultDevice?.id == first.defaultUID)
        for device in first.devices {
            let selected = try MicrophoneDevices.resolve(device.id)
            precondition(selected.id == device.id && selected.audioDeviceID == device.audioDeviceID)
        }
        do {
            _ = try MicrophoneDevices.resolve("VoiceInputQA-missing-\(UUID().uuidString)")
            preconditionFailure("失联设备不得回退到默认输入")
        } catch MicrophoneDeviceError.disconnected {}
        let after = try MicrophoneDevices.snapshot()
        precondition(after.defaultUID == first.defaultUID, "枚举与解析不能改变系统默认输入")
        let result: [String: Any] = [
            "case": "API-MIC-01", "input_device_count": first.devices.count,
            "default_available": defaultDevice != nil, "manual_resolution_passed": true,
            "missing_selection_rejected": true, "system_default_unchanged": true,
            "audio_capture_started": false, "duration_seconds": Date().timeIntervalSince(started),
            "cleanup": "no persistent changes", "passed": true
        ]
        print(String(data: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), encoding: .utf8)!)
    }
}
