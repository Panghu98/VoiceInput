import Combine
import Foundation
import VoiceInputCore

protocol MicrophoneDetecting: AnyObject {
    func startDetection(selectedUID: String?, onRMS: @escaping (Double) -> Void,
                        onFailure: @escaping (Error) -> Void,
                        completion: @escaping (Result<Void, Error>) -> Void)
    func stopDetection()
}

enum MicrophoneDetectionStopReason: String {
    case button, timeout, busy, selection, error
    case deviceChange = "device_change"
    case pageDisappear = "page_disappear"
    case windowClose = "window_close"
}

/// Like ApplicationModel, UI mutations and recorder callbacks run on the main queue.
final class MicrophoneSettingsModel: ObservableObject {
    @Published private(set) var snapshot = MicrophoneDeviceSnapshot()
    @Published private(set) var selectedUID: String?
    @Published private(set) var selectedName: String?
    @Published private(set) var deviceError: String?
    @Published private(set) var hasLoadedDevices = false
    @Published private(set) var isDetecting = false
    @Published private(set) var level = 0.0
    @Published private(set) var detectionMessage = "仅检测输入音量，不上传或保存音频。"
    @Published var isRecordingBusy = false {
        didSet { if isRecordingBusy { stopDetection(reason: .busy) } }
    }
    var onSelectionChanged: ((String?, String?) -> Void)?
    private let recorder: MicrophoneDetecting
    private let readDevices: () throws -> MicrophoneDeviceSnapshot
    private let hasPermission: () -> Bool
    private let detectionDuration: TimeInterval
    private let onDiagnostic: (String, [String: String]) -> Void
    private let deviceQueue = DispatchQueue(label: "com.panghu.voiceinput.microphone-devices")
    private var monitorTimer: Timer?
    private var monitorID: UUID?
    private var refreshInFlight = false
    private var sessionID: UUID?
    private var timeout: DispatchWorkItem?
    private var measurement = MicrophoneMeasurement()

    init(selectedUID: String?, selectedName: String?, recorder: MicrophoneDetecting,
         hasPermission: @escaping () -> Bool,
         readDevices: @escaping () throws -> MicrophoneDeviceSnapshot = MicrophoneDevices.snapshot,
         detectionDuration: TimeInterval = 10,
         onDiagnostic: @escaping (String, [String: String]) -> Void = { _, _ in }) {
        self.selectedUID = selectedUID
        self.selectedName = selectedName
        self.recorder = recorder
        self.hasPermission = hasPermission
        self.readDevices = readDevices
        self.detectionDuration = detectionDuration
        self.onDiagnostic = onDiagnostic
    }

    var currentDevice: MicrophoneDevice? { snapshot.resolve(selectedUID) }
    var disconnectedSelection: Bool {
        hasLoadedDevices && selectedUID != nil && currentDevice == nil
    }
    var currentDeviceDescription: String {
        if let deviceError { return deviceError }
        if !hasLoadedDevices { return "正在读取麦克风…" }
        if let device = currentDevice { return "当前使用：\(device.name)" }
        return selectedUID == nil ? "未检测到可用麦克风" : "所选麦克风未连接，请重新连接或选择其他麦克风"
    }

    func beginMonitoring() {
        guard monitorID == nil else { return }
        monitorID = UUID()
        refreshDevices()
        let timer = Timer(timeInterval: 0.75, repeats: true) { [weak self] _ in self?.refreshDevices() }
        RunLoop.main.add(timer, forMode: .common)
        monitorTimer = timer
    }

    func endMonitoring(reason: MicrophoneDetectionStopReason = .pageDisappear) {
        monitorTimer?.invalidate()
        monitorTimer = nil
        monitorID = nil
        stopDetection(reason: reason)
    }

    private func refreshDevices() {
        guard let monitorID, !refreshInFlight else { return }
        refreshInFlight = true
        let readDevices = readDevices
        deviceQueue.async { [weak self] in
            let result = Result { try readDevices() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.refreshInFlight = false
                guard self.monitorID == monitorID else { return }
                self.hasLoadedDevices = true
                switch result {
                case .success(let snapshot):
                    let previousDevice = self.currentDevice
                    if self.snapshot != snapshot { self.snapshot = snapshot }
                    self.deviceError = nil
                    if let uid = self.selectedUID, let device = snapshot.resolve(uid), device.name != self.selectedName {
                        self.selectedName = device.name
                        self.onSelectionChanged?(uid, device.name)
                    }
                    if self.isDetecting, self.currentDevice == nil {
                        self.failDetection(MicrophoneDeviceError.disconnected)
                    } else if self.isDetecting, previousDevice?.audioDeviceID != self.currentDevice?.audioDeviceID {
                        self.stopDetection(reason: .deviceChange)
                        self.detectionMessage = "麦克风连接已变化，请重新检测"
                    }
                case .failure(let error):
                    self.deviceError = error.localizedDescription
                    self.snapshot = MicrophoneDeviceSnapshot()
                    if self.isDetecting { self.failDetection(error) }
                }
            }
        }
    }

    func select(_ uid: String?) {
        guard !isRecordingBusy, selectedUID != uid,
              uid == nil || snapshot.devices.contains(where: { $0.id == uid }) else { return }
        stopDetection(reason: .selection)
        selectedUID = uid
        selectedName = uid.flatMap { snapshot.resolve($0)?.name }
        detectionMessage = "仅检测输入音量，不上传或保存音频。"
        onSelectionChanged?(selectedUID, selectedName)
    }

    func startDetection() {
        guard !isRecordingBusy, !isDetecting else { return }
        guard hasPermission() else { detectionMessage = "请先授权麦克风"; return }
        guard currentDevice != nil, deviceError == nil else {
            detectionMessage = currentDeviceDescription
            return
        }
        let id = UUID()
        sessionID = id
        isDetecting = true
        measurement = MicrophoneMeasurement()
        level = 0
        detectionMessage = "正在连接麦克风…"
        recorder.startDetection(selectedUID: selectedUID, onRMS: { [weak self] rms in
            guard let self, self.sessionID == id else { return }
            self.measurement.receive(rms: rms)
            self.level = self.measurement.level
            self.detectionMessage = self.measurement.outcome == .sound ? "已检测到声音" : "请对着麦克风说话"
        }, onFailure: { [weak self] error in
            guard self?.sessionID == id else { return }
            self?.failDetection(error)
        }, completion: { [weak self] result in
            guard let self, self.sessionID == id else { return }
            switch result {
            case .success:
                // Recorder readiness requires a real PCM packet, even when it is silent.
                self.measurement.receive(rms: 0)
                self.detectionMessage = "请对着麦克风说话"
            case .failure(let error): self.failDetection(error)
            }
        })
        let timeout = DispatchWorkItem { [weak self] in
            guard self?.sessionID == id else { return }
            self?.stopDetection(reason: .timeout)
        }
        self.timeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + detectionDuration, execute: timeout)
    }

    func stopDetection(reason: MicrophoneDetectionStopReason = .button) {
        guard sessionID != nil else { return }
        sessionID = nil
        timeout?.cancel()
        timeout = nil
        onDiagnostic("microphone.detection_stopped", ["reason": reason.rawValue])
        recorder.stopDetection()
        isDetecting = false
        level = 0
        detectionMessage = measurement.outcome.title
    }

    private func failDetection(_ error: Error) {
        stopDetection(reason: .error)
        detectionMessage = "无法获取音频。\(error.localizedDescription)"
    }

    deinit {
        monitorTimer?.invalidate()
        timeout?.cancel()
        if sessionID != nil { recorder.stopDetection() }
    }
}
