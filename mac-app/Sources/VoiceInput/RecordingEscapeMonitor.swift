import AppKit
import VoiceInputCore

final class RecordingEscapeMonitor {
    var onEscape: (() -> Void)?

    private var localMonitor: Any?
    private var globalMonitor: Any?

    @discardableResult
    func setRecordingActive(_ isActive: Bool) -> Bool {
        if isActive {
            return start()
        }
        stop()
        return true
    }

    func stop() {
        if let localMonitor {
            NSEvent.removeMonitor(localMonitor)
            self.localMonitor = nil
        }
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    deinit {
        stop()
    }

    private func start() -> Bool {
        guard localMonitor == nil, globalMonitor == nil else {
            return globalMonitor != nil
        }

        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard self?.shouldCancel(event) == true else { return event }
            self?.onEscape?()
            return nil
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard self?.shouldCancel(event) == true else { return }
            self?.onEscape?()
        }
        return globalMonitor != nil
    }

    private func shouldCancel(_ event: NSEvent) -> Bool {
        RecordingEscapeCancellationPolicy.shouldCancel(
            isRecording: true,
            keyCode: event.keyCode,
            isRepeat: event.isARepeat
        )
    }
}
