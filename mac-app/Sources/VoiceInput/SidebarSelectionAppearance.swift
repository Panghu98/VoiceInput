import AppKit
import SwiftUI

struct SidebarSelectionAppearance: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        let view = SidebarSelectionProbeView()
        view.setAccessibilityElement(false)
        view.setAccessibilityHidden(true)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? SidebarSelectionProbeView)?.scheduleAppearanceUpdate()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSView, context: Context) -> CGSize? {
        .zero
    }
}

private final class SidebarSelectionProbeView: NSView {
    private var appearanceUpdateScheduled = false

    override var intrinsicContentSize: NSSize { .zero }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToSuperview() {
        super.viewDidMoveToSuperview()
        scheduleAppearanceUpdate()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        scheduleAppearanceUpdate()
    }

    func scheduleAppearanceUpdate() {
        guard !appearanceUpdateScheduled else { return }
        appearanceUpdateScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.appearanceUpdateScheduled = false
            self.applyAppearance()
        }
    }

    private func applyAppearance() {
        var ancestor = superview
        while let view = ancestor {
            if let tableView = view as? NSTableView {
                tableView.selectionHighlightStyle = .none
                return
            }
            ancestor = view.superview
        }
    }
}
