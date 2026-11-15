import Foundation
@main struct BundleProbe {
    static func main() throws {
        guard let bundle = Bundle(path: CommandLine.arguments[1]) else { exit(2) }
        let version = ApplicationVersion(infoDictionary: bundle.infoDictionary)
        guard version.shortVersion == "0.1.82", version.buildNumber == "82",
              version.displayName == "0.1.82", version.accessibilityDescription == "应用版本 0.1.82" else { exit(1) }
        let result: [String: Any] = ["passed": true, "bundle": bundle.bundlePath, "display": version.displayName,
            "accessibility": version.accessibilityDescription, "internalBuild": version.buildNumber ?? "",
            "nativeWindowAcceptance": false]
        print(String(data: try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]), encoding: .utf8)!)
    }
}
