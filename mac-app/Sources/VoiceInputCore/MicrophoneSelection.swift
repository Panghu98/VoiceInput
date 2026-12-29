import Foundation

public enum MicrophoneRouting {
    public static func resolve(selectedUID: String?, availableUIDs: [String], defaultUID: String?) -> String? {
        guard let uid = selectedUID ?? defaultUID, availableUIDs.contains(uid) else { return nil }
        return uid
    }
}

public enum MicrophoneDetectionOutcome: Equatable, Sendable {
    case noAudio, silent, sound

    public var title: String {
        switch self {
        case .noAudio: "无法获取音频"
        case .silent: "未检测到声音"
        case .sound: "已检测到声音"
        }
    }
}

public struct MicrophoneMeasurement: Equatable, Sendable {
    public private(set) var outcome: MicrophoneDetectionOutcome = .noAudio
    public private(set) var level: Double = 0

    public init() {}

    public mutating func receive(rms: Double) {
        guard rms.isFinite, rms >= 0 else { level = 0; return }
        if outcome == .noAudio { outcome = .silent }
        if rms >= 0.001 { outcome = .sound }
        level = rms > 0 ? min(1, max(0, (20 * log10(rms) + 60) / 60)) : 0
    }
}
