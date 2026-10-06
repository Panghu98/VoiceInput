import SwiftUI

struct LiveWaveform: View {
    let samples: [Double]
    var currentLevel: Double = 0.03
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var historySamples: [Double] {
        let recent = Array(samples.suffix(15))
        return Array(repeating: 0.03, count: max(0, 15 - recent.count)) + recent
    }

    private var liveLevel: Double {
        currentLevel.isFinite ? min(max(currentLevel, 0), 1) : 0.03
    }

    var body: some View {
        HStack(alignment: .center, spacing: 1) {
            HStack(alignment: .center, spacing: 1) {
                ForEach(Array(historySamples.enumerated()), id: \.offset) { _, level in
                    Capsule()
                        .fill(Color.primary.opacity(0.68))
                        .frame(width: 2, height: 3 + level * 19)
                }
            }
            .animation(reduceMotion || samples.count <= 1 ? nil : .easeInOut(duration: 0.100), value: samples)

            // Live onset is independent of the slowly advancing history.
            Capsule()
                .fill(Color.primary.opacity(0.68))
                .frame(width: 2, height: 3 + liveLevel * 19)
                .transaction { transaction in
                    transaction.animation = nil
                    transaction.disablesAnimations = true
                }
        }
        .frame(width: 48, height: 26, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("实时音量声纹")
        .accessibilityValue("当前音量 \(Int(liveLevel * 100))%")
    }
}
