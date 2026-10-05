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
        captureTarget(processIdentifier: application.processIdentifier)
    }

    func captureTarget(processIdentifier: pid_t) -> TextInputTargetCapture {
        guard processIdentifier != ProcessInfo.processInfo.processIdentifier else { return .unavailable }
        guard isAccessibilityAuthorized else {
            return .target(CapturedTextInputTarget(
                processIdentifier: processIdentifier,
                focusedElement: nil
            ))
        }

        let applicationElement = AXUIElementCreateApplication(processIdentifier)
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
                processIdentifier: processIdentifier,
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
            processIdentifier: pidError == .success ? targetPID : processIdentifier,
            focusedElement: focusedElement
        ))
    }

    func insert(
        _ text: String,
        into target: CapturedTextInputTarget?
    ) -> CrossApplicationTextInsertionOutcome {
        guard !text.isEmpty else { return .notInserted }
        let copiedToClipboard = copyToClipboard(text)

        guard let confirmedTargetPID = activateAndConfirmTargetApplication(target) else {
            return copiedToClipboard ? .copiedToClipboard : .notInserted
        }

        for attempt in CrossApplicationTextInsertionPlan.default.attempts {
            switch attempt {
            case .clipboardPaste:
                if copiedToClipboard,
                   postCommandPaste(expectedTargetPID: confirmedTargetPID) {
                    return .pasted
                }
            case .unicodeTyping:
                if postUnicodeText(text, expectedTargetPID: confirmedTargetPID) {
                    return .typed
                }
            case .accessibilitySelectedText:
                if isAccessibilityAuthorized,
                   let focusedElement = target?.focusedElement,
                   insertUsingAccessibility(text, into: focusedElement) {
                    return .inserted
                }
            }
        }

        return copiedToClipboard ? .copiedToClipboard : .notInserted
    }

    private func activateAndConfirmTargetApplication(
        _ target: CapturedTextInputTarget?,
        timeout: TimeInterval = 0.75
    ) -> pid_t? {
        guard
            isAccessibilityAuthorized,
            let processIdentifier = target?.processIdentifier,
            let application = NSRunningApplication(processIdentifier: processIdentifier),
            !application.isTerminated
        else { return nil }

        if isConfirmedFrontmostTarget(processIdentifier) {
            return processIdentifier
        }

        requestTargetApplicationActivation(application)

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if isConfirmedFrontmostTarget(processIdentifier) {
                return processIdentifier
            }
            RunLoop.current.run(until: min(deadline, Date().addingTimeInterval(0.02)))
        }

        return isConfirmedFrontmostTarget(processIdentifier) ? processIdentifier : nil
    }

    private func requestTargetApplicationActivation(_ application: NSRunningApplication) {
        guard let bundleURL = application.bundleURL else {
            application.activate(options: [.activateAllWindows])
            return
        }

        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        configuration.addsToRecentItems = false
        configuration.allowsRunningApplicationSubstitution = true
        configuration.createsNewApplicationInstance = false
        configuration.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(
            at: bundleURL,
            configuration: configuration
        ) { _, _ in }
    }

    private func isConfirmedFrontmostTarget(_ processIdentifier: pid_t) -> Bool {
        CrossApplicationTextTargetGate.canPostGlobalKeyboardEvent(
            expectedPID: processIdentifier,
            frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier
        )
    }

    private func copyToClipboard(_ text: String) -> Bool {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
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

    private func postUnicodeText(_ text: String, expectedTargetPID: pid_t) -> Bool {
        guard
            isConfirmedFrontmostTarget(expectedTargetPID),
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
        guard isConfirmedFrontmostTarget(expectedTargetPID) else { return false }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private func postCommandPaste(expectedTargetPID: pid_t) -> Bool {
        guard
            isConfirmedFrontmostTarget(expectedTargetPID),
            let source = CGEventSource(stateID: .combinedSessionState),
            let keyDown = CGEvent(
                keyboardEventSource: source,
                virtualKey: 9,
                keyDown: true
            ),
            let keyUp = CGEvent(
                keyboardEventSource: source,
                virtualKey: 9,
                keyDown: false
            )
        else { return false }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        guard isConfirmedFrontmostTarget(expectedTargetPID) else { return false }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
