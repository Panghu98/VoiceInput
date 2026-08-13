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

    private let queue = DispatchQueue(label: "com.panghu.voiceinput.diagnostic-log")
    private let fileManager: FileManager
    private let formatter: ISO8601DateFormatter

    public init(
        fileURL: URL = DiagnosticLog.productionFileURL,
        maxFileBytes: Int = 1_048_576,
        fileManager: FileManager = .default
    ) {
        self.fileURL = fileURL.standardizedFileURL
        self.maxFileBytes = max(maxFileBytes, 128)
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

        let rotatedURL = fileURL.appendingPathExtension("1")
        if fileManager.fileExists(atPath: rotatedURL.path) {
            try fileManager.removeItem(at: rotatedURL)
        }
        try fileManager.moveItem(at: fileURL, to: rotatedURL)
        try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: rotatedURL.path)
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
        let normalizedValue = value.lowercased()
        if normalizedValue.contains("bearer ") || normalizedValue.contains("sk-") {
            return "<redacted>"
        }
        return sanitizeToken(String(value.prefix(500)))
    }

    private func sanitizeToken(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
            .replacingOccurrences(of: " ", with: "_")
    }
}
