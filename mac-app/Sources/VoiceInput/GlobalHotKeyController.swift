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

enum GlobalHotKeyRegistrationState: String {
    case unregistered
    case combination
    case functionKey = "function_key"
}

final class GlobalHotKeyController {
    var onEvent: ((ShortcutEvent) -> Void)?
    private(set) var registrationState: GlobalHotKeyRegistrationState = .unregistered
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var globalFunctionKeyMonitor: Any?
    private var localFunctionKeyMonitor: Any?
    private var isFunctionKeyPressed = false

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
        if let globalFunctionKeyMonitor {
            NSEvent.removeMonitor(globalFunctionKeyMonitor)
            self.globalFunctionKeyMonitor = nil
        }
        if let localFunctionKeyMonitor {
            NSEvent.removeMonitor(localFunctionKeyMonitor)
            self.localFunctionKeyMonitor = nil
        }
        if isFunctionKeyPressed {
            isFunctionKeyPressed = false
            emit(.released)
        }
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

        localFunctionKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFunctionKeyEvent(event)
            return event
        }
        globalFunctionKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFunctionKeyEvent(event)
        }

        guard localFunctionKeyMonitor != nil, globalFunctionKeyMonitor != nil else {
            unregister()
            throw GlobalHotKeyError.functionKeyMonitorUnavailable
        }
        registrationState = .functionKey
    }

    private func handleFunctionKeyEvent(_ event: NSEvent) {
        guard UInt32(event.keyCode) == ShortcutConfiguration.functionKeyCode else { return }
        let pressed = event.modifierFlags.contains(.function)
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isFunctionKeyPressed != pressed else { return }
            self.isFunctionKeyPressed = pressed
            self.emit(pressed ? .pressed : .released)
        }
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
        case .functionKeyMonitorUnavailable: "Fn 监听器启动失败，请重新打开应用后再试"
        }
    }
}
