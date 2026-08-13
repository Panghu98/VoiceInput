import AppKit
import ApplicationServices
import VoiceInputCore

struct CapturedTextInputTarget {
    let processIdentifier: pid_t
    let focusedElement: AXUIElement?
}

enum TextInputTargetCapture {
    case target(CapturedTextInputTarget)
    case secureField
    case unavailable
}

final class CrossApplicationTextInputClient {
    var isAccessibilityAuthorized: Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    func requestAccessibilityPermission() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    func openAccessibilitySettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    func captureTarget() -> TextInputTargetCapture {
        guard
            let application = NSWorkspace.shared.frontmostApplication,
            application.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return .unavailable }

        return captureTarget(application: application)
    }

    func captureTarget(bundleIdentifier: String) -> TextInputTargetCapture {
        guard
            let application = NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleIdentifier
            ).first(where: { !$0.isTerminated }),
            application.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return .unavailable }

        return captureTarget(application: application)
    }

    private func captureTarget(application: NSRunningApplication) -> TextInputTargetCapture {

        guard isAccessibilityAuthorized else {
            return .target(CapturedTextInputTarget(
                processIdentifier: application.processIdentifier,
                focusedElement: nil
            ))
        }

        let applicationElement = AXUIElementCreateApplication(application.processIdentifier)
        var focusedValue: CFTypeRef?
        let focusedError = AXUIElementCopyAttributeValue(
            applicationElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedValue
        )
        guard
            focusedError == .success,
            let focusedValue,
            CFGetTypeID(focusedValue) == AXUIElementGetTypeID()
        else {
            return .target(CapturedTextInputTarget(
                processIdentifier: application.processIdentifier,
                focusedElement: nil
            ))
        }

        let focusedElement = unsafeBitCast(focusedValue, to: AXUIElement.self)
        if attributeString(kAXSubroleAttribute, from: focusedElement) == (kAXSecureTextFieldSubrole as String) {
            return .secureField
        }

        var targetPID: pid_t = 0
        let pidError = AXUIElementGetPid(focusedElement, &targetPID)
        return .target(CapturedTextInputTarget(
            processIdentifier: pidError == .success ? targetPID : application.processIdentifier,
            focusedElement: focusedElement
        ))
    }

    func insert(
        _ text: String,
        into target: CapturedTextInputTarget?
    ) -> CrossApplicationTextInsertionOutcome {
        guard !text.isEmpty else { return .notInserted }

        if isAccessibilityAuthorized,
           let focusedElement = target?.focusedElement,
           insertUsingAccessibility(text, into: focusedElement) {
            return .inserted
        }

        guard
            isAccessibilityAuthorized,
            let processIdentifier = target?.processIdentifier,
            let application = NSRunningApplication(processIdentifier: processIdentifier),
            !application.isTerminated,
            application.activate(options: []),
            postUnicodeText(text, to: processIdentifier)
        else { return .notInserted }

        return .typed
    }

    private func attributeString(_ attribute: String, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func insertUsingAccessibility(_ text: String, into element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        guard
            AXUIElementIsAttributeSettable(
                element,
                kAXSelectedTextAttribute as CFString,
                &settable
            ) == .success,
            settable.boolValue
        else { return false }

        return AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            text as CFString
        ) == .success
    }

    private func postUnicodeText(_ text: String, to processIdentifier: pid_t) -> Bool {
        guard
            let source = CGEventSource(stateID: .combinedSessionState),
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: 0,
                keyDown: true
            ),
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: 0,
                keyDown: false
            )
        else { return false }

        let characters = Array(text.utf16)
        guard !characters.isEmpty else { return false }
        characters.withUnsafeBufferPointer { buffer in
            keyDown.keyboardSetUnicodeString(
                stringLength: buffer.count,
                unicodeString: buffer.baseAddress
            )
        }
        keyDown.postToPid(processIdentifier)
        keyUp.postToPid(processIdentifier)
        return true
    }
}
