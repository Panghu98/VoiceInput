import AppKit
import SwiftUI

struct HostedWindowCloseObserver: NSViewRepresentable {
    var onClose: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = HostedWindowCloseProbeView()
        view.closeObservation.onClose = onClose
        view.setAccessibilityElement(false)
        view.setAccessibilityHidden(true)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? HostedWindowCloseProbeView)?.closeObservation.onClose = onClose
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? HostedWindowCloseProbeView)?.closeObservation.observe(window: nil)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? { .zero }
}

private final class HostedWindowCloseProbeView: NSView {
    let closeObservation = WindowCloseObservation()

    override var intrinsicContentSize: NSSize { .zero }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        closeObservation.observe(window: window)
    }
}

/// Uses object identity so tests can verify isolation without creating native windows.
final class WindowCloseObservation {
    var onClose: (() -> Void)?
    private let notificationCenter: NotificationCenter
    private weak var window: NSObject?
    private var token: NSObjectProtocol?

    init(notificationCenter: NotificationCenter = .default) {
        self.notificationCenter = notificationCenter
    }

    func observe(window: NSObject?) {
        if let token { notificationCenter.removeObserver(token) }
        token = nil
        self.window = window
        // A nil object would subscribe to every window, so never register it.
        guard let window else { return }
        token = notificationCenter.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { [weak self, weak window] notification in
            guard let self, let window, self.window === window,
                  notification.object as? NSObject === window else { return }
            self.onClose?()
        }
    }

    deinit {
        if let token { notificationCenter.removeObserver(token) }
    }
}
