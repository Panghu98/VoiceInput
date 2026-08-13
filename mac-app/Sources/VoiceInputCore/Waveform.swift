import Foundation

public enum AudioLevelNormalizer {
    public static func normalize(
        rms: Float,
        sensitivity: WaveformSensitivity = .low
    ) -> Double {
        guard rms.isFinite, rms > 0 else { return 0.03 }
        let decibels = 20 * log10(Double(rms))
        let normalized = switch sensitivity {
        case .low: (decibels + 48) / 48
        case .standard: (decibels + 60) / 54
        case .high: (decibels + 66) / 54
        }
        return min(max(normalized, 0.03), 1)
    }
}

public struct WaveformBuffer: Equatable, Sendable {
    public let capacity: Int
    public private(set) var samples: [Double] = []

    public init(capacity: Int = 32) {
        self.capacity = max(1, capacity)
    }

    public mutating func append(_ rawValue: Double) {
        let value = rawValue.isFinite ? min(max(rawValue, 0), 1) : 0
        samples.append(value)
        if samples.count > capacity {
            samples.removeFirst(samples.count - capacity)
        }
    }

    public mutating func reset() {
        samples.removeAll(keepingCapacity: true)
    }
}
