import Foundation

public enum DiagnosticLogLevel: String, Sendable {
    case debug = "DEBUG"
    case info = "INFO"
    case warning = "WARN"
    case error = "ERROR"
}

public final class DiagnosticLog: @unchecked Sendable {
    public static let shared = DiagnosticLog()

    public let fileURL: URL
    public let maxFileBytes: Int
    public let maxArchivedFiles: Int

    private let queue = DispatchQueue(label: "com.panghu.voiceinput.diagnostic-log")
    private let fileManager: FileManager
    private let formatter: ISO8601DateFormatter

    public init(
        fileURL: URL = DiagnosticLog.productionFileURL,
        maxFileBytes: Int = 1_048_576,
        maxArchivedFiles: Int = 4,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL.standardizedFileURL
        self.maxFileBytes = max(maxFileBytes, 128)
        self.maxArchivedFiles = min(max(maxArchivedFiles, 0), 16)
        self.fileManager = fileManager
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.formatter = formatter
    }

    public static var productionFileURL: URL {
        let root = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return root
            .appendingPathComponent("Logs/VoiceInput", isDirectory: true)
            .appendingPathComponent("voice-input.log", isDirectory: false)
    }

    public func write(
        _ level: DiagnosticLogLevel,
        component: String,
        event: String,
        metadata: [String: String] = [:]
    ) {
        queue.sync {
            do {
                let line = makeLine(level: level, component: component, event: event, metadata: metadata)
                guard let data = line.data(using: .utf8) else { return }
                try prepareDirectory()
                try rotateIfNeeded(additionalBytes: data.count)
                try append(data)
            } catch {
                // 诊断日志不得影响录音与输入主链路。
            }
        }
    }

    private func prepareDirectory() throws {
        let directoryURL = fileURL.deletingLastPathComponent()
        try fileManager.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true,
            attributes: [.posixPermissions: 0o700]
        )
        try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryURL.path)
    }

    private func rotateIfNeeded(additionalBytes: Int) throws {
        guard fileManager.fileExists(atPath: fileURL.path) else { return }
        let attributes = try fileManager.attributesOfItem(atPath: fileURL.path)
        let currentBytes = (attributes[.size] as? NSNumber)?.intValue ?? 0
        guard currentBytes + additionalBytes > maxFileBytes else { return }

        guard maxArchivedFiles > 0 else {
            try fileManager.removeItem(at: fileURL)
            return
        }

        let oldestURL = archivedFileURL(index: maxArchivedFiles)
        if fileManager.fileExists(atPath: oldestURL.path) {
            try fileManager.removeItem(at: oldestURL)
        }
        if maxArchivedFiles > 1 {
            for index in stride(from: maxArchivedFiles - 1, through: 1, by: -1) {
                let sourceURL = archivedFileURL(index: index)
                guard fileManager.fileExists(atPath: sourceURL.path) else { continue }
                let destinationURL = archivedFileURL(index: index + 1)
                try fileManager.moveItem(at: sourceURL, to: destinationURL)
                try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destinationURL.path)
            }
        }
        let rotatedURL = archivedFileURL(index: 1)
        try fileManager.moveItem(at: fileURL, to: rotatedURL)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: rotatedURL.path)
    }

    private func archivedFileURL(index: Int) -> URL {
        fileURL.appendingPathExtension(String(index))
    }

    private func append(_ data: Data) throws {
        if !fileManager.fileExists(atPath: fileURL.path) {
            try data.write(to: fileURL, options: .atomic)
        } else {
            let handle = try FileHandle(forWritingTo: fileURL)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        }
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
    }

    private func makeLine(
        level: DiagnosticLogLevel,
        component: String,
        event: String,
        metadata: [String: String]
    ) -> String {
        let fields = metadata.keys.sorted().map { key in
            "\(sanitizeToken(key))=\(safeValue(metadata[key] ?? "", forKey: key))"
        }
        let suffix = fields.isEmpty ? "" : " " + fields.joined(separator: " ")
        return "\(formatter.string(from: Date())) \(level.rawValue) \(sanitizeToken(component)) \(sanitizeToken(event))\(suffix)\n"
    }

    private func safeValue(_ value: String, forKey key: String) -> String {
        let normalizedKey = key.lowercased()
        let sensitiveFragments = ["key", "token", "authorization", "audio", "text", "transcript"]
        if sensitiveFragments.contains(where: normalizedKey.contains) {
            return "<redacted>"
        }
        return sanitizeToken(String(redactSensitiveSubstrings(in: value).prefix(500)))
    }

    private func redactSensitiveSubstrings(in value: String) -> String {
        Self.sensitiveValuePatterns.reduce(value) { current, pattern in
            let range = NSRange(current.startIndex..<current.endIndex, in: current)
            return pattern.stringByReplacingMatches(
                in: current,
                options: [],
                range: range,
                withTemplate: "<redacted>"
            )
        }
    }

    private func sanitizeToken(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: " ", with: "_")
    }

    private static let sensitiveValuePatterns: [NSRegularExpression] = [
        #"(?i)\bbearer[\s:=]+[A-Za-z0-9._~+/=-]+"#,
        #"(?i)\bsk-[A-Za-z0-9_-]{4,}"#,
        #"\b[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{3,}\b"#,
        #"(?i)\b(?:api[_-]?key|token|authorization|access[_-]?key|secret)\s*[:=]\s*[^\s,;]+"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }
}

public enum DiagnosticErrorMetadata {
    public static func make(
        error: Error? = nil,
        category: String,
        safeMessage: String? = nil,
        providerCode: String? = nil
    ) -> [String: String] {
        var metadata = ["error_category": category]
        if let error {
            let nsError = error as NSError
            metadata["error_domain"] = nsError.domain
            metadata["error_code"] = String(nsError.code)
        }
        if let safeMessage, !safeMessage.isEmpty {
            metadata["error_message"] = safeMessage
        }
        if let providerCode, !providerCode.isEmpty {
            metadata["provider_code"] = providerCode
        }
        return metadata
    }
}
