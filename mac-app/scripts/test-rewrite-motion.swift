import Foundation

// Production motion values only. No window, microphone, model or target input.
@main private struct RewriteMotionTests {
    enum Failure: Error { case assertion(String) }
    static var passed = 0
    static func expect(_ name: String, _ condition: @autoclosure () -> Bool) throws {
        guard condition() else { throw Failure.assertion(name) }
        passed += 1
        print("PASS REWRITE-MOTION-\(passed) \(name)")
    }
    static func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 0.00001 }
    static func frame(_ ms: Double, reduced: Bool = false) -> RewriteCompletionFrame {
        RewriteFeedbackMotion.completion(elapsedSeconds: ms / 1_000, reduceMotion: reduced)
    }
    static func main() {
        do {
            let tiles = RewriteWordTile.allCases
            try expect("字块完整且顺序为正在改写", tiles.map(\.text).joined() == "正在改写"
                && Set(tiles.map(\.id)).count == 4)
            try expect("识别收尾和改写选择相同活动界面", ProcessingFeedback.finalizingRecognition.usesRewriteAnimation(writingMode: .rewrite)
                && ProcessingFeedback.rewriting.usesRewriteAnimation(writingMode: .rewrite))
            try expect("原声、回退和仅复制不采用改写完成动效", !ProcessingFeedback.finalizingRecognition.usesRewriteAnimation(writingMode: .verbatim)
                && !ProcessingFeedback.completedVerbatim.usesRewriteAnimation(writingMode: .rewrite)
                && !ProcessingFeedback.completedWithOriginal.usesRewriteAnimation(writingMode: .rewrite)
                && !ProcessingFeedback.manualPaste.usesRewriteAnimation(writingMode: .rewrite)
                && ProcessingFeedback.completedRewrite.usesRewriteAnimation(writingMode: .verbatim))
            try expect("只有改写完成使用已完成文案", ProcessingFeedback.completedRewrite.title == "已完成"
                && ProcessingFeedback.completedRewrite.accessibilityLabel == "已完成"
                && ProcessingFeedback.completedVerbatim.title == "输入完成")
            for tile in tiles {
                let pose = RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: 0.37, reduceMotion: false)
                let repeated = RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: 2.77, reduceMotion: false)
                try expect("字块 \(tile.text) 的循环接续", close(pose.x, repeated.x) && close(pose.y, repeated.y))
            }
            let ordered = tiles.map { RewriteFeedbackMotion.offset(for: $0, elapsedSeconds: 1.5, reduceMotion: false) }
            try expect("整理后按正确语序等距排列", zip(ordered, [0.0,16,32,48]).allSatisfy { close($0.x,$1) && close($0.y,4) })
            try expect("每帧字块都留在64乘24活动区域", (0...2_400).allSatisfy { ms in
                tiles.allSatisfy { tile in
                    let p = RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: Double(ms)/1_000, reduceMotion: false)
                    return p.x >= 0 && p.x + 12 <= 64 && p.y >= 0 && p.y + 16 <= 24
                }
            })
            try expect("减少动态效果固定显示正确语序", tiles.allSatisfy { tile in
                let first = RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: 0, reduceMotion: true)
                return close(first.x,Double(tile.rawValue)*16) && close(first.y,4)
                    && first == RewriteFeedbackMotion.offset(for: tile, elapsedSeconds: 1.234, reduceMotion: true)
            })
            try expect("画勾期间圈和文字不可见", (0..<90).allSatisfy { frame(Double($0)).circleProgress == 0 && frame(Double($0)).labelOpacity == 0 }
                && frame(45).checkProgress > 0 && frame(45).checkProgress < 1)
            try expect("勾完整后才开始画圈", frame(90).checkProgress == 1 && frame(90).circleProgress == 0
                && frame(150).checkProgress == 1 && frame(150).circleProgress > 0 && frame(150).circleProgress < 1)
            try expect("圈未画完文字绝不提前出现", (0...210).allSatisfy { frame(Double($0)).labelOpacity == 0 }
                && frame(210).circleProgress == 1 && frame(211).labelOpacity > 0)
            try expect("文案出现后仍保持同一完整勾圈", frame(240).labelOpacity > 0 && frame(240).labelOpacity < 1
                && frame(270).labelOpacity == 1 && frame(399).opacity == 1)
            try expect("400到500毫秒淡出，与共享隐藏截止一致", frame(400).opacity == 1 && close(frame(450).opacity,0.5)
                && frame(500).opacity == 0 && RecorderFeedbackTiming.totalDuration == .milliseconds(500))
            try expect("减少动态效果直接显示勾圈和文字", frame(0,reduced:true).checkProgress == 1
                && frame(0,reduced:true).circleProgress == 1 && frame(0,reduced:true).labelOpacity == 1
                && frame(499,reduced:true).opacity == 1 && frame(500,reduced:true).opacity == 0)
            try expect("每次完成从勾重新开始且过期后不会重现", frame(0).checkProgress == 0 && frame(0).circleProgress == 0
                && frame(0).labelOpacity == 0 && frame(900).opacity == 0 && frame(-1) == frame(0))
            try expect("所有进度始终有界，且描绘次序单调", (0...600).allSatisfy { ms in
                let a=frame(Double(ms)),b=frame(Double(ms+1))
                return [a.checkProgress,a.circleProgress,a.labelOpacity,a.opacity].allSatisfy { (0...1).contains($0) }
                    && a.checkProgress <= b.checkProgress && a.circleProgress <= b.circleProgress && a.labelOpacity <= b.labelOpacity
            })
            print("\(passed)/\(passed) passed. Pure production motion values; native acceptance remains separate.")
        } catch { print("FAIL \(error)"); exit(1) }
    }
}
