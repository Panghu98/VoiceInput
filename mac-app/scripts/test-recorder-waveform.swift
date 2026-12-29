import AppKit
import SwiftUI
import VoiceInputCore

@main
struct RecorderWaveformChecks {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let meter = RecorderWaveform()
        let host = NSHostingView(rootView: LiveWaveform(waveform: meter, recording: true))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 48, height: 26),
                              styleMask: [.borderless], backing: .buffered, defer: true)
        window.contentView = host
        func render() {
            host.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.025))
            precondition(!NSApp.isActive && !window.isVisible)
        }
        func findBars(_ view: NSView) -> [CALayer]? {
            let bars = view.layer?.sublayers?.filter { $0.bounds.width == 2 } ?? []
            if bars.count == 16 { return bars }
            return view.subviews.compactMap(findBars).first
        }
        func checkLevel(_ bar: CALayer, _ level: Double) {
            precondition(abs(bar.bounds.height - (3 + 19 * level)) < 0.001)
        }

        meter.append(0.1, at: 0)
        render()
        guard let bars = findBars(host) else { preconditionFailure("Expected 16 native bars") }
        precondition(host.bounds.size == NSSize(width: 48, height: 26))
        precondition(bars.first?.position.x == 2 && bars.last?.position.x == 47)
        checkLevel(bars[14], 0.1)
        checkLevel(bars[15], 0.1)
        precondition(bars.allSatisfy { $0.animation(forKey: "history") == nil })
        print("PASS first sample and fixed geometry")

        // Offscreen layers can drop animations as soon as a transaction commits.
        CATransaction.begin()
        meter.append(0.9, at: 0.02)
        render()
        checkLevel(bars[14], 0.1)
        checkLevel(bars[15], 0.9)
        precondition(bars[15].animationKeys()?.isEmpty ?? true)
        print("PASS live bar updates before history and has no animation")

        meter.append(0.2, at: 0.10)
        render()
        checkLevel(bars[13], 0.1)
        checkLevel(bars[14], 0.9)
        checkLevel(bars[15], 0.2)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            precondition(bars[14].animation(forKey: "history")?.duration == WaveformDisplayCadence.interval)
        } else {
            precondition(bars[14].animation(forKey: "history") == nil)
        }
        precondition(bars[15].animationKeys()?.isEmpty ?? true)
        CATransaction.commit()
        print("PASS history keeps the peak, live bar follows the latest packet")

        for i in 2...28 { meter.append(0.5, at: Double(i) * 0.1) }
        render()
        precondition(meter.history.samples.count == 15)
        meter.reset()
        render()
        for bar in bars {
            checkLevel(bar, 0.03)
            precondition(bar.animation(forKey: "history") == nil)
        }
        meter.append(.infinity, at: 3)
        render()
        checkLevel(bars[15], 0.03)
        print("PASS bounded history, reset and invalid samples")
    }
}
