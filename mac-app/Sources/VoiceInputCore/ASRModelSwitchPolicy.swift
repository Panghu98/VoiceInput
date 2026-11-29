import Foundation

public enum ASRModelSwitchPolicy {
    public static func switching(
        from current: ASRModelConnectionConfiguration,
        to target: ASRModel
    ) -> ASRModelConnectionConfiguration {
        guard current.model != target else { return current }
        let crossesProvider = current.model.provider != target.provider
        return ASRModelConnectionConfiguration(
            model: target,
            baseURL: target.defaultBaseURL,
            apiKey: crossesProvider ? "" : current.apiKey
        )
    }
}
