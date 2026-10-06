import SwiftUI

struct LiveWaveform: View {
    let samples: [Double]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var visibleSamples: [Double] {
        let recent = Array(samples.suffix(16))
        return Array(repeating: 0.03, count: max(0, 16 - recent.count)) + recent
    }

    var body: some View {
        HStack(alignment: .center, spacing: 1) {
            ForEach(Array(visibleSamples.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Color.primary.opacity(0.68))
                    .frame(width: 2, height: 3 + level * 19)
            }
        }
        .frame(width: 48, height: 26, alignment: .trailing)
        .animation(reduceMotion || samples.count <= 1 ? nil : .easeInOut(duration: 0.100), value: samples)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("实时音量声纹")
        .accessibilityValue("当前音量 \(Int((samples.last ?? 0) * 100))%")
    }
}
