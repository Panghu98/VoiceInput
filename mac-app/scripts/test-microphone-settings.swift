import AppKit
import Foundation
import VoiceInputCore

private final class FakeMicrophone: MicrophoneDetecting {
    var starts = 0
    var stops = 0
    var selectedUID: String?
    var level: ((Double) -> Void)?
    var fail: ((Error) -> Void)?
    var completion: ((Result<Void, Error>) -> Void)?
    func startDetection(selectedUID: String?, onRMS: @escaping (Double) -> Void,
                        onFailure: @escaping (Error) -> Void,
                        completion: @escaping (Result<Void, Error>) -> Void) {
        starts += 1
        self.selectedUID = selectedUID
        level = onRMS
        fail = onFailure
        self.completion = completion
    }
    func stopDetection() { stops += 1 }
}

private final class DeviceFixture {
    private let lock = NSLock()
    private var snapshot = MicrophoneDeviceSnapshot(devices: [
        MicrophoneDevice(id: "a", name: "测试设备", audioDeviceID: 1),
        MicrophoneDevice(id: "b", name: "测试设备", audioDeviceID: 2)
    ], defaultUID: "a")
    func read() -> MicrophoneDeviceSnapshot { lock.lock(); defer { lock.unlock() }; return snapshot }
    func update(_ value: MicrophoneDeviceSnapshot) { lock.lock(); snapshot = value; lock.unlock() }
}

@main
struct MicrophoneSettingsChecks {
    static func wait(_ label: String, until ready: () -> Bool) {
        let deadline = Date().addingTimeInterval(2)
        while !ready(), Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.005)) }
        precondition(ready(), label)
    }

    static func main() {
        let started = Date()
        var passed = 0
        func check(_ condition: Bool, _ label: String) {
            precondition(condition, label)
            passed += 1
            print("✓ UT-MIC-04 \(label)")
        }
        let fixture = DeviceFixture()
        let fake = FakeMicrophone()
        var authorized = true
        var diagnostics: [(String, [String: String])] = []
        let model = MicrophoneSettingsModel(selectedUID: nil, selectedName: nil, recorder: fake,
            hasPermission: { authorized }, readDevices: fixture.read, detectionDuration: 0.08,
            onDiagnostic: { diagnostics.append(($0, $1)) })
        model.beginMonitoring()
        wait("加载设备") { model.hasLoadedDevices }
        check(model.currentDevice?.id == "a", "自动选择默认输入")
        var saved: String?
        model.onSelectionChanged = { uid, _ in saved = uid }
        model.select("b")
        check(saved == "b" && model.currentDevice?.audioDeviceID == 2, "同名设备通过 UID 区分并保存")
        authorized = false
        model.startDetection()
        check(fake.starts == 0 && !model.isDetecting, "无权限不能采集")
        authorized = true
        model.startDetection()
        model.startDetection()
        check(fake.starts == 1 && fake.selectedUID == "b", "重复点击不会启动第二条采集")
        fake.completion?(.success(()))
        fake.level?(0)
        wait("静音超时") { !model.isDetecting }
        check(model.detectionMessage == "未检测到声音" && fake.stops == 1, "真实送音后的静音结果不同于连接失败")
        check(diagnostics.last?.1["reason"] == "timeout", "静音截止记录 timeout 原因")

        model.startDetection()
        fake.completion?(.success(()))
        fake.level?(0.02)
        check(model.level > 0 && model.detectionMessage == "已检测到声音", "音量和结果响应")
        let oldLevel = fake.level
        let oldCompletion = fake.completion
        let oldFailure = fake.fail
        model.select(nil)
        check(!model.isDetecting && fake.stops == 2 && saved == nil, "选择变更停止采集并保存自动模式")
        check(diagnostics.last?.1["reason"] == "selection", "选择变更记录 selection 原因")
        model.startDetection()
        oldLevel?(1)
        oldCompletion?(.failure(MicrophoneDeviceError.disconnected))
        oldFailure?(MicrophoneDeviceError.disconnected)
        check(model.isDetecting && model.level == 0 && model.detectionMessage == "正在连接麦克风…", "旧会话回调不影响新会话")
        model.isRecordingBusy = true
        model.select("a")
        model.startDetection()
        check(!model.isDetecting && fake.stops == 3 && fake.starts == 3 && model.selectedUID == nil,
              "正式录音抢占时先停止检测且禁止新选择和检测")
        check(diagnostics.last?.1["reason"] == "busy", "正式录音抢占记录 busy 原因")
        model.isRecordingBusy = false

        model.startDetection()
        fake.fail?(MicrophoneDeviceError.routingFailed)
        check(!model.isDetecting && model.detectionMessage.hasPrefix("无法获取音频"), "采集失败释放资源并显示原因")
        check(diagnostics.last?.1["reason"] == "error", "采集失败记录 error 原因")
        model.startDetection()
        model.endMonitoring(reason: .pageDisappear)
        check(!model.isDetecting && fake.stops == 5, "离开页面停止检测")
        check(diagnostics.last?.1["reason"] == "page_disappear", "离开页面记录 page_disappear 原因")
        model.startDetection()
        model.endMonitoring(reason: .windowClose)
        check(!model.isDetecting && fake.stops == 6 && diagnostics.last?.1["reason"] == "window_close",
              "窗口关闭与离开页面的停止原因可区分")
        model.startDetection()
        model.stopDetection(reason: .button)
        check(!model.isDetecting && fake.stops == 7 && diagnostics.last?.1["reason"] == "button",
              "按钮主动停止记录 button 原因")
        let eventsAfterStop = diagnostics.count
        model.stopDetection(reason: .button)
        model.endMonitoring(reason: .windowClose)
        check(fake.stops == 7 && diagnostics.count == eventsAfterStop, "重复停止不会重复释放或记录原因")
        model.beginMonitoring()
        model.select("b")
        fixture.update(MicrophoneDeviceSnapshot(devices: [MicrophoneDevice(id: "a", name: "设备一", audioDeviceID: 1)], defaultUID: "a"))
        wait("断连更新") { model.disconnectedSelection }
        let startsBeforeDisconnected = fake.starts
        model.startDetection()
        check(model.selectedUID == "b" && fake.starts == startsBeforeDisconnected && !model.isDetecting,
              "手动设备断连保持选择且禁止默认回退")
        fixture.update(MicrophoneDeviceSnapshot(devices: [MicrophoneDevice(id: "b", name: "重连设备", audioDeviceID: 3)], defaultUID: "b"))
        wait("重新连接") { model.currentDevice?.audioDeviceID == 3 }
        check(model.selectedName == "重连设备" && model.selectedUID == "b", "设备重连允许对象 ID 变化")
        model.select(nil)
        model.startDetection()
        wait("无音频截止") { !model.isDetecting }
        check(model.detectionMessage == "无法获取音频", "没有收到 PCM 时不会报告静音通过")

        // Make the next detection survive until a periodic device refresh.
        let routeFake = FakeMicrophone()
        var routeDiagnostics: [(String, [String: String])] = []
        let routeModel = MicrophoneSettingsModel(selectedUID: nil, selectedName: nil, recorder: routeFake,
            hasPermission: { true }, readDevices: fixture.read, detectionDuration: 2,
            onDiagnostic: { routeDiagnostics.append(($0, $1)) })
        routeModel.beginMonitoring()
        wait("第二轮加载") { routeModel.hasLoadedDevices }
        routeModel.startDetection()
        routeFake.completion?(.success(()))
        fixture.update(MicrophoneDeviceSnapshot(devices: [MicrophoneDevice(id: "a", name: "新默认", audioDeviceID: 4)], defaultUID: "a"))
        wait("默认设备切换") { !routeModel.isDetecting }
        check(routeFake.stops == 1 && routeModel.detectionMessage == "麦克风连接已变化，请重新检测",
              "检测中默认设备改变停止旧采集且不误标设备名")
        check(routeDiagnostics.last?.1["reason"] == "device_change", "设备变化记录 device_change 原因")
        routeModel.endMonitoring()
        model.endMonitoring()
        check((diagnostics + routeDiagnostics).allSatisfy {
            $0.0 == "microphone.detection_stopped" && $0.1.count == 1 && $0.1["reason"] != nil
        }, "停止诊断只包含事件名与固定原因")

        let windowFake = FakeMicrophone()
        let windowModel = MicrophoneSettingsModel(selectedUID: nil, selectedName: nil, recorder: windowFake,
            hasPermission: { true }, readDevices: fixture.read, detectionDuration: 2)
        windowModel.beginMonitoring()
        wait("窗口用例加载设备") { windowModel.hasLoadedDevices }
        let center = NotificationCenter()
        let ownWindow = NSObject()
        let otherWindow = NSObject()
        let observation = WindowCloseObservation(notificationCenter: center)
        observation.onClose = { windowModel.endMonitoring(reason: .windowClose) }
        windowModel.startDetection()
        center.post(name: NSWindow.willCloseNotification, object: ownWindow)
        check(windowModel.isDetecting && windowFake.stops == 0, "未关联窗口时忽略关闭通知")
        observation.observe(window: ownWindow)
        center.post(name: NSWindow.willCloseNotification, object: otherWindow)
        center.post(name: NSWindow.willCloseNotification, object: nil)
        check(windowModel.isDetecting && windowFake.stops == 0, "非所属窗口及空对象关闭不停止检测")
        center.post(name: NSWindow.willCloseNotification, object: ownWindow)
        check(!windowModel.isDetecting && windowFake.stops == 1, "所属窗口关闭停止检测")
        windowModel.startDetection()
        observation.observe(window: otherWindow)
        center.post(name: NSWindow.willCloseNotification, object: ownWindow)
        check(windowModel.isDetecting && windowFake.stops == 1, "关联窗口改变后忽略旧窗口关闭")
        center.post(name: NSWindow.willCloseNotification, object: otherWindow)
        check(!windowModel.isDetecting && windowFake.stops == 2, "关联窗口改变后新窗口关闭仍停止检测")
        windowModel.startDetection()
        observation.observe(window: nil)
        center.post(name: NSWindow.willCloseNotification, object: otherWindow)
        check(windowModel.isDetecting && windowFake.stops == 2, "移除窗口关联后取消关闭观察")
        windowModel.endMonitoring()
        print("结果：\(passed) 通过；耗时 \(String(format: "%.3f", Date().timeIntervalSince(started))) 秒；仅可控后端，未使用真实麦克风")
    }
}
