import AppKit

@main
struct TestMainWindowSize {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        let foregroundBefore = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let suite = "com.panghu.voiceinput.qa.window-size.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "mainWindowGoldenRatioSizeApplied")
        var failures = 0
        var checks = 0
        func check(_ condition: @autoclosure () -> Bool, _ message: String) {
            checks += 1
            if condition() { print("PASS \(message)") }
            else { failures += 1; print("FAIL \(message)") }
        }
        func contentSize(_ window: NSWindow) -> NSSize {
            window.contentRect(forFrameRect: window.frame).size
        }
        let window = NSWindow(
            contentRect: NSRect(x: 120, y: 240, width: 810, height: 500),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false
        window.titleVisibility = .hidden
        let originalTop = window.frame.maxY
        check(MainWindowSizeMigration.applyIfNeeded(to: window, isWelcomePresented: false, defaults: defaults), "已迁移过黄金比例的旧窗口仍更新到新尺寸")
        check(contentSize(window) == NSSize(width: 810, height: 630), "实际内容尺寸为 810×630")
        check(window.frame.maxY == originalTop && window.frame.minX == 120, "保持窗口左上位置")
        check(defaults.bool(forKey: MainWindowSizeMigration.completedKey), "真实偏好写入迁移标记")
        check(defaults.bool(forKey: "mainWindowGoldenRatioSizeApplied"), "保留旧版迁移记录")
        let reloaded = UserDefaults(suiteName: suite)!
        window.setContentSize(NSSize(width: 960, height: 620))
        check(!MainWindowSizeMigration.applyIfNeeded(to: window, isWelcomePresented: false, defaults: reloaded), "重载偏好后不重复迁移")
        check(contentSize(window) == NSSize(width: 960, height: 620), "保留用户后续尺寸")
        defaults.removeObject(forKey: MainWindowSizeMigration.completedKey)
        window.setContentSize(NSSize(width: 980, height: 700))
        check(!MainWindowSizeMigration.applyIfNeeded(to: window, isWelcomePresented: true, defaults: defaults), "欢迎页跳过尺寸更新")
        check(contentSize(window) == NSSize(width: 980, height: 700) && !defaults.bool(forKey: MainWindowSizeMigration.completedKey), "欢迎页尺寸及未完成标记保留")
        check(MainWindowSizeMigration.applyIfNeeded(to: window, isWelcomePresented: false, defaults: defaults), "离开欢迎页后可以更新")
        check(contentSize(window) == NSSize(width: 810, height: 630), "欢迎页结束后尺寸正确")
        check(!window.isVisible && !window.isKeyWindow && !application.isActive, "测试窗口始终未显示或激活")
        check(NSWorkspace.shared.frontmostApplication?.processIdentifier == foregroundBefore, "前台应用未变化")
        print("Window frame: \(window.frame.width)×\(window.frame.height); content: \(contentSize(window).width)×\(contentSize(window).height)")
        print("\(checks - failures) passed; \(failures) failed")
        if failures > 0 { exit(1) }
    }
}
