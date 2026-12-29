import AppKit
import VoiceInputCore

@main
struct ShortcutCaptureChecks {
    @MainActor static func main() {
        let view = ShortcutCaptureNSView(frame: .zero)
        var captured: ShortcutConfiguration?
        view.onCapture = { captured = $0 }

        func check(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags, _ characters: String, _ expectedName: String?) {
            captured = nil
            let event = NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0,
                context: nil, characters: characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode
            )!
            view.keyDown(with: event)
            precondition(captured?.displayName == expectedName)
            if let captured { precondition(captured.keyCode == UInt32(keyCode)) }
        }

        check(105, [.function], "\u{F710}", "F13")
        check(105, [], "", "F13")
        check(111, [.function], "\u{F70F}", "F12")
        check(6, [.shift], "z", "Shift + Z")
        check(6, [], "z", nil)
        print("5 shortcut capture checks passed")
    }
}
