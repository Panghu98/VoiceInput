import AppKit
import Combine
import QuartzCore
import SwiftUI

final class RecorderOverlayWindowController {
    private enum Layout {
        static let panelSize = NSSize(width: RecorderOverlayLayout.width + 40, height: RecorderOverlayLayout.height + 40)
        static let contentPadding: CGFloat = 20
        static let contentBottomMargin: CGFloat = 24
    }

    private let panel: NSPanel
    private var cancellables: Set<AnyCancellable> = []
    private var lastState: RecorderUIState?
    private var hideGeneration = 0

    init(model: ApplicationModel) {
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Layout.panelSize),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configurePanel(model: model)

        model.$recorderState
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.updateVisibility(for: state)
            }
            .store(in: &cancellables)
    }

    func synchronize(with state: RecorderUIState) {
        updateVisibility(for: state)
    }

    private func configurePanel(model: ApplicationModel) {
        panel.identifier = NSUserInterfaceItemIdentifier("recorder-overlay")
        panel.title = "声流录音状态"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.level = .floating
        panel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .transient,
            .ignoresCycle,
        ]
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.animationBehavior = .none

        let rootView = RecorderPanel()
            .environmentObject(model)
            .padding(Layout.contentPadding)
            .frame(
                width: Layout.panelSize.width,
                height: Layout.panelSize.height,
                alignment: .center
            )

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.sizingOptions = []
        hostingView.safeAreaRegions = []
        hostingView.frame = NSRect(origin: .zero, size: Layout.panelSize)
        panel.contentView = hostingView
        // A titled panel adds titlebar height to its contentRect even when hidden.
        panel.setFrame(NSRect(origin: .zero, size: Layout.panelSize), display: false)
        panel.orderOut(nil)
    }

    private func updateVisibility(for state: RecorderUIState) {
        hideGeneration += 1
        let currentHideGeneration = hideGeneration
        defer { lastState = state }

        guard state != .idle else {
            guard lastState == .completed || lastState == .cancelled,
                  !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
                panel.orderOut(nil)
                panel.alphaValue = 1
                return
            }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.24
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 0
            } completionHandler: { [weak self] in
                guard let self else { return }
                guard self.hideGeneration == currentHideGeneration else {
                    self.panel.alphaValue = 1
                    return
                }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1
            }
            return
        }

        panel.alphaValue = 1
        // Keep the panel anchored for the entire session, including error feedback.
        if !panel.isVisible {
            guard positionOnCurrentScreen() else {
                panel.orderOut(nil)
                return
            }
        }
        panel.orderFrontRegardless()
    }

    @discardableResult
    private func positionOnCurrentScreen() -> Bool {
        let mouseLocation = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first else {
            return false
        }

        let visibleFrame = screen.visibleFrame
        let origin = NSPoint(
            x: visibleFrame.midX - Layout.panelSize.width / 2,
            y: visibleFrame.minY + Layout.contentBottomMargin - Layout.contentPadding
        )
        panel.setFrameOrigin(origin)
        return true
    }
}
