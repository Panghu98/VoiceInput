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
        switch (shortVersion, buildNumber) {
        case let (shortVersion?, buildNumber?):
            return "\(shortVersion) (\(buildNumber))"
        case let (shortVersion?, nil):
            return shortVersion
        case let (nil, buildNumber?):
            return "构建 \(buildNumber)"
        case (nil, nil):
            return "开发构建"
        }
    }

    public var accessibilityDescription: String {
        switch (shortVersion, buildNumber) {
        case let (shortVersion?, buildNumber?):
            return "应用版本 \(shortVersion)，构建 \(buildNumber)"
        case let (shortVersion?, nil):
            return "应用版本 \(shortVersion)"
        case let (nil, buildNumber?):
            return "应用构建 \(buildNumber)"
        case (nil, nil):
            return "应用版本 开发构建"
        }
    }

    private static func nonEmptyValue(_ value: String?) -> String? {
        guard let trimmedValue = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmedValue.isEmpty else {
            return nil
        }
        return trimmedValue
    }
}
