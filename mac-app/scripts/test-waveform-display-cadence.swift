import Foundation

// Display pacing only. Does not open audio devices, a window or the network.
@main struct WaveformDisplayCadenceTests {
    static func main() {
        var passed = 0
        func check(_ condition: Bool, _ name: String) {
            guard condition else { fatalError(name) }
            passed += 1
            print("PASS WAVE-\(passed) \(name)")
        }
        var cadence = WaveformDisplayCadence()
        check(cadence.sample(0.2, at: 0) == 0.2, "first real level appears immediately")
        check(cadence.sample(0.9, at: 0.02) == nil && cadence.sample(0.3, at: 0.08) == nil,
              "20ms source frames do not advance the history every time")
        check(cadence.sample(0.1, at: 0.1) == 0.9, "a brief peak survives within the display bucket")
        check(cadence.sample(0.2, at: 0.2) == 0.2, "an emitted peak is not reused in the next bucket")
        cadence.reset()
        check(cadence.sample(0.4, at: 0.21) == 0.4, "a new recording has no leftover display delay")
        _ = cadence.sample(1, at: 0.22)
        cadence.reset()
        check(cadence.sample(0.1, at: 0.23) == 0.1 && cadence.sample(0.2, at: 0.33) == 0.2,
              "reset discards the previous recording's pending peak")
        for step in [0.005, 0.010, 0.020] {
            var paced = WaveformDisplayCadence()
            var emitted = 0
            for tick in 0...Int((1 / step).rounded()) {
                if paced.sample(0.5, at: Double(tick) * step) != nil { emitted += 1 }
            }
            check(emitted == 11, "\(Int(step * 1000))ms hardware cadence gives first sample plus ten display updates per second")
        }
        cadence.reset()
        check(cadence.sample(1, at: .nan) == nil && cadence.sample(0.3, at: 20) == 0.3,
              "invalid timestamps cannot poison the next recording frame")
        check(cadence.sample(1, at: 20.05) == nil && cadence.sample(0, at: 22) == 1,
              "a scheduling gap emits one observed peak without synthesizing extra history")
        check(cadence.sample(.infinity, at: 22.1) == 0 && cadence.sample(2, at: 22.2) == 1,
              "display values remain finite and bounded")
        print("\(passed)/\(passed) passed; pure display pacing only")
    }
}
