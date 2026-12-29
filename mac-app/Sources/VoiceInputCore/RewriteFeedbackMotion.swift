import Foundation

public enum RewriteWordTile: Int, CaseIterable, Identifiable, Sendable {
    case zheng, zai, gai, xie
    public var id: Int { rawValue }
    public var text: String {
        switch self {
        case .zheng: "正"
        case .zai: "在"
        case .gai: "改"
        case .xie: "写"
        }
    }
}

public struct RewriteTileOffset: Equatable, Sendable {
    public let x: Double
    public let y: Double
}

public struct RewriteCompletionFrame: Equatable, Sendable {
    public let checkProgress: Double
    public let circleProgress: Double
    public let labelOpacity: Double
    public let opacity: Double
}

/// Presentation values never schedule, delay or perform input delivery.
public enum RewriteFeedbackMotion {
    public static let cycleSeconds = 2.4

    public static func offset(for tile: RewriteWordTile, elapsedSeconds: Double, reduceMotion: Bool) -> RewriteTileOffset {
        let destination = Double(tile.rawValue) * 16
        guard !reduceMotion else { return RewriteTileOffset(x: destination, y: 4) }
        let origin = Double([1, 0, 3, 2][tile.rawValue]) * 16
        let lane = tile.rawValue.isMultiple(of: 2) ? -4.0 : 4.0
        let phase = max(0, elapsedSeconds).truncatingRemainder(dividingBy: cycleSeconds) / cycleSeconds
        let poses: [(time: Double, x: Double, y: Double)] = [
            (0, origin, 4), (0.14, origin, 4), (0.22, origin, 4 + lane),
            (0.38, destination, 4 + lane), (0.46, destination, 4), (0.76, destination, 4),
            (0.84, destination, 4 - lane), (0.95, origin, 4 - lane), (1, origin, 4),
        ]
        for index in 1..<poses.count where phase <= poses[index].time {
            let from = poses[index - 1], to = poses[index]
            let progress = easeInOut((phase - from.time) / (to.time - from.time))
            return RewriteTileOffset(x: from.x + (to.x - from.x) * progress,
                                     y: from.y + (to.y - from.y) * progress)
        }
        return RewriteTileOffset(x: origin, y: 4)
    }

    public static func completion(elapsedSeconds: Double, reduceMotion: Bool) -> RewriteCompletionFrame {
        let elapsed = max(0, elapsedSeconds)
        return RewriteCompletionFrame(
            checkProgress: reduceMotion ? 1 : 1 - pow(1 - clamp(elapsed / 0.090), 2),
            circleProgress: reduceMotion ? 1 : clamp((elapsed - 0.090) / 0.120),
            labelOpacity: reduceMotion ? 1 : clamp((elapsed - 0.210) / 0.060),
            opacity: elapsed >= RecorderFeedbackTiming.totalSeconds ? 0
                : reduceMotion ? 1 : 1 - clamp((elapsed - 0.400) / 0.100)
        )
    }

    private static func clamp(_ value: Double) -> Double { max(0, min(1, value)) }

    // Matches the approved preview's cubic-bezier(0.77, 0, 0.175, 1).
    private static func easeInOut(_ value: Double) -> Double {
        let x = clamp(value)
        if x == 0 || x == 1 { return x }
        var lower = 0.0, upper = 1.0
        for _ in 0..<16 {
            let t = (lower + upper) / 2
            let curveX = 3 * (1 - t) * (1 - t) * t * 0.77 + 3 * (1 - t) * t * t * 0.175 + t * t * t
            if curveX < x { lower = t } else { upper = t }
        }
        let t = (lower + upper) / 2
        return 3 * (1 - t) * t * t + t * t * t
    }
}
