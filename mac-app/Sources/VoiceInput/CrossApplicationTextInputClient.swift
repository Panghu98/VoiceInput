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
        into target: CapturedTextInputTarget?,
        isStillValid: () -> Bool = { true }
    ) -> CrossApplicationTextInsertionOutcome {
        guard !text.isEmpty, isStillValid() else { return .notInserted }
        let confirmedTargetPID = activateAndConfirmTargetApplication(target, isStillValid: isStillValid)
        // Activation can pump the main run loop, allowing Escape or a newer session.
        // Do not change even the clipboard if that invalidated this insertion.
        guard isStillValid() else { return .notInserted }
        let copiedToClipboard = copyToClipboard(text, isStillValid: isStillValid)
        guard isStillValid() else { return .notInserted }
        guard let confirmedTargetPID else {
            return copiedToClipboard ? .copiedToClipboard : .notInserted
        }

        for attempt in CrossApplicationTextInsertionPlan.default.attempts {
            guard isStillValid() else { return .notInserted }
            switch attempt {
            case .clipboardPaste:
                if copiedToClipboard,
                   postCommandPaste(expectedTargetPID: confirmedTargetPID, isStillValid: isStillValid) {
                    return .pasted
                }
            case .unicodeTyping:
                if postUnicodeText(text, expectedTargetPID: confirmedTargetPID, isStillValid: isStillValid) {
                    return .typed
                }
            case .accessibilitySelectedText:
                if isAccessibilityAuthorized,
                   let focusedElement = target?.focusedElement,
                   insertUsingAccessibility(text, into: focusedElement, isStillValid: isStillValid) {
                    return .inserted
                }
            }
        }

        guard isStillValid() else { return .notInserted }
        return copiedToClipboard ? .copiedToClipboard : .notInserted
    }

    private func activateAndConfirmTargetApplication(
        _ target: CapturedTextInputTarget?,
        timeout: TimeInterval = 0.75,
        isStillValid: () -> Bool
    ) -> pid_t? {
        guard
            isStillValid(),
            isAccessibilityAuthorized,
            let processIdentifier = target?.processIdentifier,
            let application = NSRunningApplication(processIdentifier: processIdentifier),
            !application.isTerminated
        else { return nil }

        if isConfirmedFrontmostTarget(processIdentifier) {
            return isStillValid() ? processIdentifier : nil
        }
        guard isStillValid() else { return nil }
        requestTargetApplicationActivation(application)
        return Self.waitForTargetActivation(
            timeout: timeout,
            isStillValid: isStillValid,
            isTargetConfirmed: { self.isConfirmedFrontmostTarget(processIdentifier) }
        ) ? processIdentifier : nil
    }

    /// The injected wait is the same reentrant boundary used by AppKit activation.
    /// Tests replace only that boundary and never activate an app or send input.
    static func waitForTargetActivation(
        timeout: TimeInterval,
        isStillValid: () -> Bool,
        isTargetConfirmed: () -> Bool,
        runUntil: (Date) -> Void = { RunLoop.current.run(until: $0) }
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard isStillValid() else { return false }
            if isTargetConfirmed() { return isStillValid() }
            runUntil(min(deadline, Date().addingTimeInterval(0.02)))
        }
        return isStillValid() && isTargetConfirmed() && isStillValid()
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

    private func copyToClipboard(_ text: String, isStillValid: () -> Bool) -> Bool {
        guard isStillValid() else { return false }
        let pasteboard = NSPasteboard.general
        guard isStillValid() else { return false }
        pasteboard.clearContents()
        guard isStillValid() else { return false }
        return pasteboard.setString(text, forType: .string)
    }

    private func attributeString(_ attribute: String, from element: AXUIElement) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else {
            return nil
        }
        return value as? String
    }

    private func insertUsingAccessibility(_ text: String, into element: AXUIElement,
                                          isStillValid: () -> Bool) -> Bool {
        guard isStillValid() else { return false }
        var settable = DarwinBoolean(false)
        guard
            AXUIElementIsAttributeSettable(
                element,
                kAXSelectedTextAttribute as CFString,
                &settable
            ) == .success,
            settable.boolValue
        else { return false }

        guard isStillValid() else { return false }
        return AXUIElementSetAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            text as CFString
        ) == .success
    }

    private func postUnicodeText(_ text: String, expectedTargetPID: pid_t,
                                 isStillValid: () -> Bool) -> Bool {
        guard
            isStillValid(),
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
        guard isConfirmedFrontmostTarget(expectedTargetPID), isStillValid() else { return false }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private func postCommandPaste(expectedTargetPID: pid_t, isStillValid: () -> Bool) -> Bool {
        guard
            isStillValid(),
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
        guard isConfirmedFrontmostTarget(expectedTargetPID), isStillValid() else { return false }
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
