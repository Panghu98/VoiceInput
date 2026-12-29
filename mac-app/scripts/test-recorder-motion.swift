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
    static func coordinates(_ segments: [RecorderGlyphSegment]) -> [Double] {
        segments.flatMap { [$0.startX, $0.startY, $0.endX, $0.endY] }
    }
    static func nearGlyph(_ lhs: [RecorderGlyphSegment], _ rhs: [RecorderGlyphSegment]) -> Bool {
        lhs.count == rhs.count && zip(coordinates(lhs), coordinates(rhs)).allSatisfy { near($0, $1) }
    }
    static func glyph(_ phase: Double, progress: Double = 0, reduced: Bool = false) -> [RecorderGlyphSegment] {
        RecorderWorkingGlyph.segments(activityElapsedSeconds: phase, completionProgress: progress, reduceMotion: reduced)
    }

    static func main() {
        let startedAt = Date()
        do {
            try expect("one 500ms budget includes the final fade", RecorderFeedbackTiming.totalDuration == .milliseconds(500)
                       && near(RecorderFeedbackTiming.fadeStartSeconds, 11.0 / 30))
            try expect("success starts in the unchanged 22pt working slot", near(frame(0).iconScale, 1)
                       && frame(0).opacity == 1 && frame(0).glyphProgress == 0)
            try expect("success morph is in flight at 100ms without scaling", frame(100).glyphProgress > 0
                       && frame(100).glyphProgress < 1 && frame(100).iconScale == 1)
            try expect("working lines finish their checkmark at 200ms", frame(199).glyphProgress < 1
                       && frame(200).glyphProgress == 1)
            try expect("success holds a static completed mark before fading", (200...366).allSatisfy {
                let pose = frame(Double($0))
                return pose.iconScale == 1 && pose.glyphProgress == 1 && pose.opacity == 1
            })
            try expect("success never introduces a halo or bounce", (0...500).allSatisfy {
                let pose = frame(Double($0))
                return pose.iconScale == 1 && pose.ringOpacity == 0 && pose.ringScale == 1
            })
            try expect("the whole card is half faded at 433.333ms", near(frame(1_300.0 / 3).opacity, 0.5))
            try expect("success is completely hidden at 500ms", frame(499).opacity > 0
                       && frame(500).opacity == 0 && frame(1_000).opacity == 0)
            try expect("cancel begins immediately at 1.06", near(frame(0, cancelled: true).iconScale, 1.06)
                       && frame(0, cancelled: true).opacity == 1)
            try expect("cancel cross finishes by 100ms", near(frame(100, cancelled: true).glyphOpacity, 1))
            try expect("cancel contracts to 0.88 at 116.667ms", near(frame(350.0 / 3, cancelled: true).iconScale, 0.88))
            try expect("cancel settles at 300ms without halo", near(frame(300, cancelled: true).iconScale, 1)
                       && frame(300, cancelled: true).ringOpacity == 0)
            try expect("cancel uses the same 366.667-500ms fade", near(frame(1_100.0 / 3, cancelled: true).opacity, 1)
                       && near(frame(1_300.0 / 3, cancelled: true).opacity, 0.5) && frame(500, cancelled: true).opacity == 0)
            for cancelled in [false, true] {
                let states = [0.0, 100, 150, 300, 367, 433, 499].map { frame($0, cancelled: cancelled, reduced: true) }
                try expect("reduced motion \(cancelled ? "cancel" : "success") stays static until 500ms",
                           states.allSatisfy { $0.opacity == 1 && $0.iconScale == 1 && $0.glyphProgress == 1
                               && $0.glyphOpacity == 1 && $0.ringOpacity == 0 }
                           && frame(500, cancelled: cancelled, reduced: true).opacity == 0)
            }
            try expect("recording shrink runs independently for 220ms", near(RecorderFeedbackTiming.contractionSeconds, 0.220)
                       && near(RecorderFeedbackTiming.recordingFadeSeconds, 0.070))
            try expect("300ms no longer hides success or cancellation", frame(300).opacity == 1
                       && frame(300, cancelled: true).opacity == 1)
            let progress = (0...200).map { frame(Double($0)).glyphProgress }
            try expect("success morph moves forward without restarting", zip(progress, progress.dropFirst()).allSatisfy { $0 <= $1 })
            try expect("negative scheduler offset cannot rewind the initial pose", frame(-1) == frame(0))
            for cancelled in [false, true] {
                let states = (0...600).map { frame(Double($0), cancelled: cancelled) }
                try expect("\(cancelled ? "cancel" : "success") frames stay bounded and never reappear after hiding",
                           states.allSatisfy { (0...1).contains($0.opacity) && (0...1).contains($0.glyphProgress)
                               && (0...1).contains($0.glyphOpacity) && (0...0.4).contains($0.ringOpacity)
                               && $0.iconScale > 0 && $0.iconScale < 1.11 }
                           && states.dropFirst(500).allSatisfy { $0.opacity == 0 })
            }

            let origin: ContinuousClock.Instant = .now
            let successAt = origin.advanced(by: .milliseconds(1_234))
            let workingPhase = RecorderWorkingGlyph.activityElapsedSeconds(
                origin: origin, sampledAt: successAt, completionStartedAt: nil
            )
            let frozenPhases = [0, 50, 100, 200, 499].map { milliseconds in
                RecorderWorkingGlyph.activityElapsedSeconds(
                    origin: origin,
                    sampledAt: successAt.advanced(by: .milliseconds(milliseconds)),
                    completionStartedAt: successAt
                )
            }
            try expect("success freezes the actual working phase at the business event",
                       near(workingPhase, 1.234) && frozenPhases.allSatisfy { near($0, workingPhase) })
            try expect("success at zero milliseconds has exactly the preceding three line positions",
                       nearGlyph(glyph(workingPhase), glyph(frozenPhases[0], progress: frame(0).glyphProgress)))
            try expect("working bars have a 900ms cycle with distinct phases",
                       nearGlyph(glyph(0.173), glyph(1.073)) && !nearGlyph(glyph(0.173), glyph(0.473)))

            let finished = glyph(0, progress: 1)
            try expect("the final three segments form one continuous checkmark",
                       finished.count == 3
                       && near(finished[0].endX, finished[1].startX) && near(finished[0].endY, finished[1].startY)
                       && near(finished[1].endX, finished[2].startX) && near(finished[1].endY, finished[2].startY)
                       && finished[0].endX > finished[0].startX && finished[0].endY > finished[0].startY
                       && finished[1].endX > finished[1].startX && finished[1].endY < finished[1].startY
                       && finished[2].endX > finished[2].startX && finished[2].endY < finished[2].startY)
            let phases = [0.0, 0.081, 0.3, 0.599, 0.899]
            try expect("every interrupted working phase reaches the same static checkmark at 200ms",
                       phases.allSatisfy { phase in
                           (200...499).allSatisfy { nearGlyph(glyph(phase, progress: frame(Double($0)).glyphProgress), finished) }
                       })
            try expect("all morph frames stay inside the fixed 22pt icon slot",
                       phases.allSatisfy { phase in
                           (0...200).allSatisfy { coordinates(glyph(phase, progress: frame(Double($0)).glyphProgress))
                               .allSatisfy { (2...20).contains($0) } }
                       })
            try expect("the first morph step does not jump away from the working bars",
                       phases.allSatisfy { phase in
                           zip(coordinates(glyph(phase)), coordinates(glyph(phase, progress: frame(0.001).glyphProgress)))
                               .allSatisfy { abs($0 - $1) < 0.001 }
                       })
            try expect("reduced motion uses static working bars and an immediate complete checkmark",
                       nearGlyph(glyph(0, reduced: true), glyph(0.571, reduced: true))
                       && nearGlyph(glyph(0.571, progress: frame(0, reduced: true).glyphProgress, reduced: true), finished))
            let freshOrigin = successAt.advanced(by: .seconds(1))
            let freshPhase = RecorderWorkingGlyph.activityElapsedSeconds(
                origin: freshOrigin, sampledAt: freshOrigin, completionStartedAt: nil
            )
            try expect("a new icon lifetime starts its own phase without retaining old success",
                       freshPhase == 0 && !nearGlyph(glyph(freshPhase), finished))
            try expect("a completion arriving before an icon is mounted has a bounded starting phase",
                       RecorderWorkingGlyph.activityElapsedSeconds(
                           origin: freshOrigin, sampledAt: freshOrigin, completionStartedAt: successAt
                       ) == 0)
            print(String(format: "\(passed)/\(passed) passed; %.3fs. Deterministic timeline only; real animation acceptance is still required.", Date().timeIntervalSince(startedAt)))
        } catch {
            print("FAIL \(error)")
            exit(1)
        }
    }
}
