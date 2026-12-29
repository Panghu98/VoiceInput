import Foundation

public struct QASimulatedInputConfiguration: Equatable, Sendable {
    public static let defaultCompletionDelay = 1.2
    public static let minimumCompletionDelayMilliseconds = 250
    public static let maximumCompletionDelayMilliseconds = 60_000

    public let text: String
    public let targetBundleIdentifier: String?
    public let completionDelay: TimeInterval
    public let processingDelay: TimeInterval

    public init?(arguments: [String]) {
        guard
            let defaultsSuite = Self.value(after: "--qa-defaults-suite", in: arguments),
            defaultsSuite.hasPrefix("VoiceInputQA.")
        else { return nil }

        guard
            let rawText = Self.value(after: "--qa-simulated-input", in: arguments),
            let text = Self.nonEmpty(rawText)
        else { return nil }

        let completionDelay: TimeInterval
        if let rawDelay = Self.value(after: "--qa-simulation-delay-ms", in: arguments) {
            guard
                let milliseconds = Int(rawDelay),
                Self.minimumCompletionDelayMilliseconds...Self.maximumCompletionDelayMilliseconds ~= milliseconds
            else { return nil }
            completionDelay = Double(milliseconds) / 1_000
        } else {
            completionDelay = Self.defaultCompletionDelay
        }

        if let rawDelay = Self.value(after: "--qa-processing-delay-ms", in: arguments) {
            guard let milliseconds = Int(rawDelay), (250...10_000).contains(milliseconds) else { return nil }
            self.processingDelay = Double(milliseconds) / 1_000
        } else {
            self.processingDelay = 0.25
        }
        self.text = text
        self.targetBundleIdentifier = Self.value(after: "--qa-target-bundle-id", in: arguments)
            .flatMap(Self.nonEmpty)
        self.completionDelay = completionDelay
    }

    private static func value(after flag: String, in arguments: [String]) -> String? {
        guard
            let index = arguments.firstIndex(of: flag),
            arguments.indices.contains(index + 1)
        else { return nil }
        return arguments[index + 1]
    }

    private static func nonEmpty(_ value: String) -> String? {
        let trimmedValue = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedValue.isEmpty ? nil : trimmedValue
    }
}
