import AppKit
import SwiftUI
import VoiceInputCore

struct MicrophoneSettingsView: View {
    @ObservedObject var microphone: MicrophoneSettingsModel
    let permission: MicrophonePermissionState
    let permissionAction: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("输入设备", selection: Binding<String?>(
                get: { microphone.selectedUID }, set: { microphone.select($0) }
            )) {
                Text("自动检测").tag(String?.none)
                if let uid = microphone.selectedUID,
                   !microphone.snapshot.devices.contains(where: { $0.id == uid }) {
                    Text("\(microphone.selectedName ?? "所选麦克风")（未连接）").tag(Optional(uid))
                }
                ForEach(microphone.snapshot.devices) { device in
                    Text(device.name).tag(Optional(device.id))
                }
            }
            .pickerStyle(.menu)
            .disabled(microphone.isRecordingBusy)
            .accessibilityLabel("麦克风")
            .help(microphone.selectedName ?? "自动检测跟随 macOS 默认输入设备")

            Text(microphone.currentDeviceDescription)
                .font(AppTypography.secondary)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if microphone.selectedUID == nil {
                Text("自动检测跟随 macOS 默认输入设备。")
                    .font(AppTypography.secondary).foregroundStyle(.secondary)
            }
            Divider()
            ProgressView(value: microphone.level, total: 1)
                .progressViewStyle(.linear)
                .accessibilityLabel("麦克风输入音量")
                .accessibilityValue("\(Int(microphone.level * 100))%")
            HStack(alignment: .center, spacing: 12) {
                Text(microphone.isRecordingBusy ? "录音结束后可切换麦克风" : microphone.detectionMessage)
                    .font(AppTypography.secondary)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if permission == .authorized {
                    Button(microphone.isDetecting ? "停止检测" : "检测麦克风") {
                        if microphone.isDetecting { microphone.stopDetection(reason: .button) }
                        else { microphone.startDetection() }
                    }
                    .disabled(microphone.isRecordingBusy || (!microphone.isDetecting && microphone.currentDevice == nil))
                } else {
                    Button(permission == .notDetermined ? "授权麦克风" : "打开系统设置", action: permissionAction)
                        .disabled(microphone.isRecordingBusy)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { microphone.beginMonitoring() }
        .onDisappear { microphone.stopDetection(reason: .pageDisappear) }
        .background(HostedWindowCloseObserver {
            microphone.stopDetection(reason: .windowClose)
        })
    }
}
