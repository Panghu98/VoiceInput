import AppKit
import SwiftUI
import VoiceInputCore

struct ShortcutCaptureView: NSViewRepresentable {
    let onCapture: (ShortcutConfiguration) -> Void
    let onCancel: () -> Void

    func makeNSView(context: Context) -> ShortcutCaptureNSView {
        let view = ShortcutCaptureNSView()
        view.onCapture = onCapture
        view.onCancel = onCancel
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureNSView, context: Context) {
        nsView.onCapture = onCapture
        nsView.onCancel = onCancel
        DispatchQueue.main.async { nsView.window?.makeFirstResponder(nsView) }
    }
}

final class ShortcutCaptureNSView: NSView {
    var onCapture: ((ShortcutConfiguration) -> Void)?
    var onCancel: (() -> Void)?
    private var eventMonitor: Any?

    override var acceptsFirstResponder: Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let eventMonitor {
            NSEvent.removeMonitor(eventMonitor)
            self.eventMonitor = nil
        }
        if window != nil {
            eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { [weak self] event in
                guard let self, event.window === self.window else { return event }
                switch event.type {
                case .keyDown:
                    self.captureKeyDown(event)
                case .flagsChanged:
                    self.captureFlagsChanged(event)
                default:
                    break
                }
                return nil
            }
        }
        DispatchQueue.main.async { self.window?.makeFirstResponder(self) }
    }

    override func keyDown(with event: NSEvent) {
        captureKeyDown(event)
    }

    override func flagsChanged(with event: NSEvent) {
        captureFlagsChanged(event)
    }

    deinit {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
    }

    private func captureKeyDown(_ event: NSEvent) {
        if event.keyCode == 53 {
            onCancel?()
            return
        }

        var modifiers: ShortcutModifiers = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.command) { modifiers.insert(.command) }

        guard let keyName = keyName(for: event), !keyName.isEmpty else { return }
        guard !modifiers.isEmpty || functionKeyCodes.contains(event.keyCode) else { return }
        var components: [String] = []
        if modifiers.contains(.control) { components.append("Control") }
        if modifiers.contains(.option) { components.append("Option") }
        if modifiers.contains(.shift) { components.append("Shift") }
        if modifiers.contains(.command) { components.append("Command") }
        components.append(keyName)

        onCapture?(ShortcutConfiguration(
            keyCode: UInt32(event.keyCode),
            modifiers: modifiers,
            displayName: components.joined(separator: " + ")
        ))
    }

    private func captureFlagsChanged(_ event: NSEvent) {
        guard UInt32(event.keyCode) == ShortcutConfiguration.functionKeyCode else { return }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.function) else { return }
        let conflictingFlags: NSEvent.ModifierFlags = [.control, .option, .shift, .command]
        guard flags.intersection(conflictingFlags).isEmpty else { return }
        onCapture?(.functionKey)
    }

    private func keyName(for event: NSEvent) -> String? {
        switch event.keyCode {
        case 36: return "Return"
        case 48: return "Tab"
        case 49: return "Space"
        case 51: return "Delete"
        case 123: return "←"
        case 124: return "→"
        case 125: return "↓"
        case 126: return "↑"
        case 122: return "F1"
        case 120: return "F2"
        case 99: return "F3"
        case 118: return "F4"
        case 96: return "F5"
        case 97: return "F6"
        case 98: return "F7"
        case 100: return "F8"
        case 101: return "F9"
        case 109: return "F10"
        case 103: return "F11"
        case 111: return "F12"
        default:
            return event.charactersIgnoringModifiers?.uppercased()
        }
    }

    private var functionKeyCodes: Set<UInt16> {
        [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111]
    }
}

struct ShortcutCaptureSheet: View {
    @EnvironmentObject private var model: ApplicationModel
    @State private var captured: ShortcutConfiguration?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "keyboard")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.blue)
                .frame(width: 40, height: 40)
                .background(Color.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))

            VStack(alignment: .leading, spacing: 6) {
                Text("录音快捷键").font(.title3.weight(.semibold))
                Text("按下新的快捷键，Esc 取消。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.blue.opacity(0.06))
                    .stroke(Color.blue.opacity(0.35), lineWidth: 1)
                VStack(spacing: 8) {
                    Text(captured?.displayName ?? model.shortcutConfiguration.displayName)
                        .font(.system(size: 18, weight: .semibold))
                    if captured != nil {
                        Label("已选择", systemImage: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                    if captured?.isStandaloneFunctionKey == true {
                        Text("若 Fn 同时触发输入源、表情或听写，请先在 macOS 键盘设置中关闭对应动作")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
            }
            .frame(height: 116)
            .overlay {
                ShortcutCaptureView(
                    onCapture: { captured = $0 },
                    onCancel: { model.cancelShortcutCapture() }
                )
                .opacity(0.01)
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                captured == nil
                    ? "当前快捷键 \(model.shortcutConfiguration.displayName)"
                    : "新快捷键 \(captured?.displayName ?? "")，已选择"
            )
            .accessibilityHint("按下组合键、F1 到 F12，或单独按 Fn")

            if !model.shortcutError.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Label(model.shortcutError, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    Spacer()
                    if model.isShortcutAccessibilityPermissionRequired {
                        Button("授权辅助功能") {
                            model.requestShortcutAccessibilityPermission()
                        }
                        .font(.caption)
                    }
                }
            }

            HStack {
                Spacer()
                Button("取消") { model.cancelShortcutCapture() }
                    .keyboardShortcut(.cancelAction)
                Button("保存") {
                    if let captured { model.saveShortcut(captured) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(captured == nil)
            }
        }
        .padding(24)
        .frame(width: 430)
    }
}
