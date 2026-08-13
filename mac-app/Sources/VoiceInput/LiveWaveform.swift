import SwiftUI

struct LiveWaveform: View {
    let samples: [Double]

    private var visibleSamples: [Double] {
        let recent = Array(samples.suffix(32))
        return Array(repeating: 0.03, count: max(0, 32 - recent.count)) + recent
    }

    var body: some View {
        HStack(alignment: .center, spacing: 1) {
            ForEach(Array(visibleSamples.enumerated()), id: \.offset) { _, level in
                Capsule()
                    .fill(Color.primary.opacity(0.68))
                    .frame(width: 3, height: 3 + level * 31)
            }
        }
        .frame(width: 136, height: 38, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("实时音量声纹")
        .accessibilityValue("当前音量 \(Int((samples.last ?? 0) * 100))%")
    }
}
