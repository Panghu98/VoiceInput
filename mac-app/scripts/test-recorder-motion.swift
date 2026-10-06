import Foundation

// Pure timeline checks. No app/window, microphone, network or text input is used.
@main private struct RecorderMotionTests {
    enum Failure: Error { case assertion(String) }
    static var passed = 0

    static func expect(_ label: String, _ check: @autoclosure () -> Bool) throws {
        guard check() else { throw Failure.assertion(label) }
        passed += 1
        print("PASS MOTION-\(String(format: "%02d", passed)) \(label)")
    }
    static func near(_ actual: Double, _ expected: Double) -> Bool { abs(actual - expected) < 0.000001 }
    static func frame(_ ms: Double, cancelled: Bool = false, reduced: Bool = false) -> RecorderFeedbackFrame {
        RecorderFeedbackTiming.frame(elapsedSeconds: ms / 1_000, cancelled: cancelled, reduceMotion: reduced)
    }

    static func main() {
        let startedAt = Date()
        do {
            try expect("one 300ms budget includes the final fade", RecorderFeedbackTiming.totalDuration == .milliseconds(300)
                       && near(RecorderFeedbackTiming.fadeStartSeconds, 0.220))
            try expect("success begins immediately at 0.76 without old spinner delay", near(frame(0).iconScale, 0.76)
                       && frame(0).opacity == 1 && frame(0).glyphProgress == 0)
            try expect("success reaches 1.10 at 100ms", near(frame(100).iconScale, 1.10))
            try expect("checkmark finishes by 110ms", near(frame(110).glyphProgress, 1))
            try expect("success settles at 180ms", near(frame(180).iconScale, 1))
            try expect("success halo is gone at 220ms", frame(220).ringOpacity == 0
                       && near(frame(220).ringScale, 1.45) && frame(220).opacity == 1)
            try expect("the whole card is half faded at 260ms", near(frame(260).opacity, 0.5))
            try expect("success is completely hidden at 300ms", frame(299).opacity > 0
                       && frame(300).opacity == 0 && frame(1_000).opacity == 0)
            try expect("cancel begins immediately at 1.06", near(frame(0, cancelled: true).iconScale, 1.06)
                       && frame(0, cancelled: true).opacity == 1)
            try expect("cancel cross finishes by 60ms", frame(60, cancelled: true).glyphOpacity == 1)
            try expect("cancel contracts to 0.88 at 70ms", near(frame(70, cancelled: true).iconScale, 0.88))
            try expect("cancel settles at 180ms without halo", near(frame(180, cancelled: true).iconScale, 1)
                       && frame(180, cancelled: true).ringOpacity == 0)
            try expect("cancel uses the same 220-300ms fade", frame(220, cancelled: true).opacity == 1
                       && near(frame(260, cancelled: true).opacity, 0.5) && frame(300, cancelled: true).opacity == 0)
            for cancelled in [false, true] {
                let states = [0.0, 70, 100, 180, 220, 260, 299].map { frame($0, cancelled: cancelled, reduced: true) }
                try expect("reduced motion \(cancelled ? "cancel" : "success") stays static until 300ms",
                           states.allSatisfy { $0.opacity == 1 && $0.iconScale == 1 && $0.glyphProgress == 1
                               && $0.glyphOpacity == 1 && $0.ringOpacity == 0 }
                           && frame(300, cancelled: cancelled, reduced: true).opacity == 0)
            }
            try expect("recording shrink runs independently for 220ms", near(RecorderFeedbackTiming.contractionSeconds, 0.220)
                       && near(RecorderFeedbackTiming.recordingFadeSeconds, 0.070))
            try expect("negative scheduler offset cannot rewind the initial pose", frame(-1) == frame(0))
            for cancelled in [false, true] {
                let states = (0...600).map { frame(Double($0), cancelled: cancelled) }
                try expect("\(cancelled ? "cancel" : "success") frames stay bounded and never reappear after hiding",
                           states.allSatisfy { (0...1).contains($0.opacity) && (0...1).contains($0.glyphProgress)
                               && (0...1).contains($0.glyphOpacity) && (0...0.4).contains($0.ringOpacity)
                               && $0.iconScale > 0 && $0.iconScale < 1.11 }
                           && states.dropFirst(300).allSatisfy { $0.opacity == 0 })
            }
            print(String(format: "\(passed)/\(passed) passed; %.3fs. Deterministic timeline only; real animation acceptance is still required.", Date().timeIntervalSince(startedAt)))
        } catch {
            print("FAIL \(error)")
            exit(1)
        }
    }
}
