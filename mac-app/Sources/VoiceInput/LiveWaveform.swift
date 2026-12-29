import SwiftUI
import VoiceInputCore

// Only the small meter observes microphone packets. The two windows observe ApplicationModel.
final class RecorderWaveform: ObservableObject {
    @Published private(set) var currentLevel = 0.03
    @Published private(set) var history = WaveformBuffer(capacity: 15)
    private var cadence = WaveformDisplayCadence()

    func append(_ level: Double, at time: TimeInterval) {
        let live = level.isFinite ? min(max(level, 0), 1) : 0.03
        if currentLevel != live { currentLevel = live }
        if let sample = cadence.sample(level, at: time) { history.append(sample) }
    }

    func reset() {
        cadence.reset()
        history.reset()
        currentLevel = 0.03
    }
}

struct LiveWaveform: View {
    @ObservedObject var waveform: RecorderWaveform
    let recording: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let level = recording ? waveform.currentLevel : 0.03
        WaveformBars(samples: recording ? waveform.history.samples : [], live: level, reduceMotion: reduceMotion)
            .frame(width: 48, height: 26)
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("实时音量声纹")
            .accessibilityValue("当前音量 \(Int(level * 100))%")
    }
}

// Keep the layout fixed. Core Animation interpolates history without resizing SwiftUI views.
private struct WaveformBars: NSViewRepresentable {
    let samples: [Double]
    let live: Double
    let reduceMotion: Bool

    func makeCoordinator() -> [CALayer] { (0..<16).map { _ in CALayer() } }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: NSRect(x: 0, y: 0, width: 48, height: 26))
        view.wantsLayer = true
        for (i, bar) in context.coordinator.enumerated() {
            bar.position = CGPoint(x: 2 + 3 * i, y: 13)
            bar.cornerRadius = 1
            view.layer?.addSublayer(bar)
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        let bars = context.coordinator
        let color = Color.primary.opacity(0.68).resolve(in: context.environment).cgColor
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        for (index, bar) in bars.enumerated() {
            let offset = index - (15 - samples.count)
            let level = index == 15 ? live : offset < 0 ? 0.03 : samples[offset]
            let height = 3 + level * 19
            if bar.backgroundColor != color { bar.backgroundColor = color }
            if reduceMotion || samples.count <= 1 { bar.removeAnimation(forKey: "history") }
            guard bar.bounds.height != height else { continue }
            if index < 15 && !reduceMotion && samples.count > 1 && bar.bounds.height > 0 {
                let animation = CABasicAnimation(keyPath: "bounds.size.height")
                animation.fromValue = bar.presentation()?.bounds.height ?? bar.bounds.height
                animation.toValue = height
                animation.duration = WaveformDisplayCadence.interval
                animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                bar.add(animation, forKey: "history")
            }
            bar.bounds.size = CGSize(width: 2, height: height)
        }
    }
}
