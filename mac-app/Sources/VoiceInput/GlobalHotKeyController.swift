import AppKit
import ApplicationServices
import Carbon.HIToolbox
import VoiceInputCore

private func globalHotKeyHandler(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return noErr }
    let controller = Unmanaged<GlobalHotKeyController>.fromOpaque(userData).takeUnretainedValue()
    switch GetEventKind(event) {
    case UInt32(kEventHotKeyPressed): controller.emit(.pressed)
    case UInt32(kEventHotKeyReleased): controller.emit(.released)
    default: break
    }
    return noErr
}

private func functionKeyTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    if let userInfo {
        let controller = Unmanaged<GlobalHotKeyController>.fromOpaque(userInfo).takeUnretainedValue()
        controller.handleFunctionKeyEvent(type: type, event: event)
    }
    // This tap only observes; the input method must still receive its events.
    return Unmanaged.passUnretained(event)
}

enum GlobalHotKeyRegistrationState: String {
    case unregistered
    case combination
    case functionKey = "function_key"
}

final class GlobalHotKeyController {
    var onEvent: ((ShortcutEvent) -> Void)?
    var onFunctionKeyAvailabilityChanged: ((GlobalHotKeyError?) -> Void)?
    private(set) var registrationState: GlobalHotKeyRegistrationState = .unregistered
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var functionKeyTap: CFMachPort?
    private var functionKeySource: CFRunLoopSource?
    private var functionKeyHealthTimer: Timer?
    private var inputSourceObserver: NSObjectProtocol?
    private var wakeObserver: NSObjectProtocol?
    private var functionKeyState = FunctionKeyEdgeState()

    init() {
        var eventTypes = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        InstallEventHandler(
            GetApplicationEventTarget(),
            globalHotKeyHandler,
            eventTypes.count,
            &eventTypes,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandlerRef
        )
    }

    func register(_ configuration: ShortcutConfiguration) throws {
        unregister()
        if configuration.isStandaloneFunctionKey {
            try registerStandaloneFunctionKey()
            return
        }
        let identifier = EventHotKeyID(signature: 0x534C4F57, id: 1)
        let status = RegisterEventHotKey(
            configuration.keyCode,
            carbonModifiers(configuration.modifiers),
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        guard status == noErr else {
            throw GlobalHotKeyError.registrationFailed(status)
        }
        registrationState = .combination
    }

    func unregister() {
        registrationState = .unregistered
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        functionKeyHealthTimer?.invalidate()
        functionKeyHealthTimer = nil
        if let inputSourceObserver {
            DistributedNotificationCenter.default().removeObserver(inputSourceObserver)
            self.inputSourceObserver = nil
        }
        if let wakeObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver)
            self.wakeObserver = nil
        }
        removeFunctionKeyTap()
        if let released = functionKeyState.reset(functionDown: false) { emit(released) }
    }

    static var isAccessibilityAuthorized: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    static func requestAccessibilityPermission() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    fileprivate func emit(_ event: ShortcutEvent) {
        onEvent?(event)
    }

    deinit {
        unregister()
        if let eventHandlerRef { RemoveEventHandler(eventHandlerRef) }
    }

    private func carbonModifiers(_ modifiers: ShortcutModifiers) -> UInt32 {
        var value: UInt32 = 0
        if modifiers.contains(.control) { value |= UInt32(controlKey) }
        if modifiers.contains(.option) { value |= UInt32(optionKey) }
        if modifiers.contains(.shift) { value |= UInt32(shiftKey) }
        if modifiers.contains(.command) { value |= UInt32(cmdKey) }
        return value
    }

    private func registerStandaloneFunctionKey() throws {
        guard Self.isAccessibilityAuthorized else {
            throw GlobalHotKeyError.accessibilityPermissionRequired
        }

        try installFunctionKeyTap()
        inputSourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil, queue: .main
        ) { [weak self] _ in self?.rebuildFunctionKeyTap(reason: "input_source_changed") }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.rebuildFunctionKeyTap(reason: "wake") }
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.checkFunctionKeyHealth()
        }
        timer.tolerance = 0.025
        functionKeyHealthTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private var physicalFunctionKeyDown: Bool {
        CGEventSource.flagsState(.hidSystemState).contains(.maskSecondaryFn)
    }

    private func installFunctionKeyTap() throws {
        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(1) << CGEventType.flagsChanged.rawValue,
            callback: functionKeyTapCallback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { throw GlobalHotKeyError.functionKeyMonitorUnavailable }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            CFMachPortInvalidate(tap)
            throw GlobalHotKeyError.functionKeyMonitorUnavailable
        }
        // Keep the previous tap alive until the replacement has been created.
        removeFunctionKeyTap()
        if let released = functionKeyState.reset(functionDown: physicalFunctionKeyDown) { emit(released) }
        functionKeyTap = tap
        functionKeySource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        guard CGEvent.tapIsEnabled(tap: tap) else {
            removeFunctionKeyTap()
            throw GlobalHotKeyError.functionKeyMonitorUnavailable
        }
        registrationState = .functionKey
        DiagnosticLog.shared.write(.info, component: "hotkey", event: "hid_tap.registered",
                                   metadata: ["mode": "listen_only", "input_source": currentInputSourceID])
    }

    private var currentInputSourceID: String {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return "unknown" }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    private func removeFunctionKeyTap() {
        if let functionKeySource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), functionKeySource, .commonModes)
            CFRunLoopSourceInvalidate(functionKeySource)
        }
        if let functionKeyTap { CFMachPortInvalidate(functionKeyTap) }
        functionKeySource = nil
        functionKeyTap = nil
    }

    private func rebuildFunctionKeyTap(reason: String) {
        do {
            guard Self.isAccessibilityAuthorized else { throw GlobalHotKeyError.accessibilityPermissionRequired }
            try installFunctionKeyTap()
            onFunctionKeyAvailabilityChanged?(nil)
        } catch {
            // Do not claim that a stale or inaccessible listener is usable.
            removeFunctionKeyTap()
            registrationState = .unregistered
            if let released = functionKeyState.reset(functionDown: physicalFunctionKeyDown) { emit(released) }
            onFunctionKeyAvailabilityChanged?(Self.isAccessibilityAuthorized
                ? .functionKeyMonitorUnavailable : .accessibilityPermissionRequired)
        }
        DiagnosticLog.shared.write(.info, component: "hotkey", event: "hid_tap.recovery",
                                   metadata: ["reason": reason, "state": registrationState.rawValue])
    }

    private func checkFunctionKeyHealth() {
        guard let functionKeyTap else { return }
        if IsSecureEventInputEnabled() {
            if let released = functionKeyState.reset(functionDown: physicalFunctionKeyDown) { emit(released) }
            return
        }
        if !CGEvent.tapIsEnabled(tap: functionKeyTap) {
            recoverDisabledFunctionKeyTap()
        }
        // Repair only releases. Never manufacture a press from a sampled flag.
        if let released = functionKeyState.reconcile(functionDown: physicalFunctionKeyDown) { emit(released) }
    }

    private func recoverDisabledFunctionKeyTap() {
        guard let functionKeyTap, !IsSecureEventInputEnabled() else { return }
        if let released = functionKeyState.reset(functionDown: physicalFunctionKeyDown) { emit(released) }
        CGEvent.tapEnable(tap: functionKeyTap, enable: true)
        if !CGEvent.tapIsEnabled(tap: functionKeyTap) {
            removeFunctionKeyTap()
            registrationState = .unregistered
            onFunctionKeyAvailabilityChanged?(Self.isAccessibilityAuthorized
                ? .functionKeyMonitorUnavailable : .accessibilityPermissionRequired)
        } else if registrationState != .functionKey {
            registrationState = .functionKey
            onFunctionKeyAvailabilityChanged?(nil)
        }
    }

    fileprivate func handleFunctionKeyEvent(type: CGEventType, event: CGEvent) {
        guard functionKeyTap != nil else { return }
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            recoverDisabledFunctionKeyTap()
            return
        }
        guard type == .flagsChanged, !IsSecureEventInputEnabled() else { return }
        if let edge = functionKeyState.handle(
            keyCode: UInt32(event.getIntegerValueField(.keyboardEventKeycode)),
            functionDown: event.flags.contains(.maskSecondaryFn)
        ) { emit(edge) }
    }
}

enum GlobalHotKeyError: LocalizedError {
    case registrationFailed(OSStatus)
    case accessibilityPermissionRequired
    case functionKeyMonitorUnavailable

    var errorDescription: String? {
        switch self {
        case .registrationFailed(let status): "快捷键注册失败（\(status)），可能与其他应用冲突"
        case .accessibilityPermissionRequired: "单独使用 Fn 需要辅助功能权限；授权后请再次保存"
        case .functionKeyMonitorUnavailable: "无法启动 Fn 全局监听，请检查系统的辅助功能与输入监控权限，或更换录音快捷键"
        }
    }
}
