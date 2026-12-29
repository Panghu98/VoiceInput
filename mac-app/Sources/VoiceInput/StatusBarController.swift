import AppKit
import VoiceInputCore

/// An explicit status item is required because MenuBarExtra opens a menu on the primary click.
final class StatusBarController: NSObject {
    private let item: NSStatusItem
    private let model: ApplicationModel
    private let open: (AppPage) -> Void

    init(model: ApplicationModel, open: @escaping (AppPage) -> Void) {
        self.model = model
        self.open = open
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "声流")
            button.image?.isTemplate = true
            button.toolTip = "打开声流主页"
            button.setAccessibilityLabel("打开声流主页")
            button.target = self
            button.action = #selector(activate(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    @objc private func activate(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            makeMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
        } else {
            open(.home)
        }
    }

    private func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(action("打开声流主页", selector: #selector(showHome)))
        menu.addItem(action("显示历史记录", selector: #selector(showHistory)))
        menu.addItem(action("将词汇添加到词典", selector: #selector(addWord)))
        menu.addItem(.separator())
        let settings = action("设置…", selector: #selector(showSettings), key: ",")
        settings.isEnabled = !model.isShortcutSheetPresented
        menu.addItem(settings)
        let microphone = NSMenuItem(title: "选择麦克风", action: nil, keyEquivalent: "")
        microphone.isEnabled = !model.isInputBusy
        let devices = NSMenu()
        devices.autoenablesItems = false
        let system = action("跟随系统默认", selector: #selector(selectMicrophone(_:)))
        system.representedObject = ""
        system.state = model.microphoneSettings.selectedUID == nil ? .on : .off
        devices.addItem(system)
        for device in model.microphoneSettings.snapshot.devices {
            let entry = action(device.name, selector: #selector(selectMicrophone(_:)))
            entry.representedObject = device.id
            entry.state = model.microphoneSettings.selectedUID == device.id ? .on : .off
            devices.addItem(entry)
        }
        if model.microphoneSettings.disconnectedSelection {
            let missing = NSMenuItem(title: (model.microphoneSettings.selectedName ?? "所选麦克风") + "（未连接）", action: nil, keyEquivalent: "")
            missing.state = .on; missing.isEnabled = false; devices.addItem(missing)
        }
        microphone.submenu = devices
        menu.addItem(microphone)
        menu.addItem(.separator())
        let version = NSMenuItem(title: "版本 " + ApplicationVersion(infoDictionary: Bundle.main.infoDictionary).displayName, action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        menu.addItem(action("关于声流", selector: #selector(showAbout)))
        menu.addItem(action("检查更新…", selector: #selector(showAbout)))
        menu.addItem(action("退出声流", selector: #selector(quit), key: "q"))
        return menu
    }

    private func action(_ title: String, selector: Selector, key: String = "") -> NSMenuItem {
        let entry = NSMenuItem(title: title, action: selector, keyEquivalent: key)
        entry.target = self
        return entry
    }
    @objc private func showHome() { open(.home) }
    @objc private func showHistory() { open(.history) }
    @objc private func showSettings() {
        open(AppPage(rawValue: model.settingsPage.rawValue) ?? .models)
    }
    @objc private func showAbout() { open(.about) }
    @objc private func addWord() { open(.dictionary); model.isAddingDictionaryWord = true }
    @objc private func selectMicrophone(_ sender: NSMenuItem) {
        guard let uid = sender.representedObject as? String else { return }
        model.microphoneSettings.select(uid.isEmpty ? nil : uid)
    }
    @objc private func quit() { model.quitApplication() }
    deinit { NSStatusBar.system.removeStatusItem(item) }
}
