import Foundation

public struct ApplicationVersion: Equatable, Sendable {
    public let shortVersion: String?
    public let buildNumber: String?

    public init(infoDictionary: [String: Any]?) {
        shortVersion = Self.nonEmptyValue(
            infoDictionary?["CFBundleShortVersionString"] as? String
        )
        buildNumber = Self.nonEmptyValue(
            infoDictionary?["CFBundleVersion"] as? String
        )
    }

    public var displayName: String {
        shortVersion ?? "开发构建"
    }

    public var accessibilityDescription: String {
        "应用版本 \(displayName)"
    }

    private static func nonEmptyValue(_ value: String?) -> String? {
        guard let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedValue.isEmpty else {
            return nil
        }
        return trimmedValue
    }
}
