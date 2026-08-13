#!/usr/bin/env swift

import Foundation
import Darwin

private struct LocalModelConfiguration: Decodable {
    struct Stage: Decodable {
        let model: String
        let baseURL: String
        let apiKey: String
    }

    let asr: Stage
}

private enum ProbeError: LocalizedError {
    case usage
    case invalidConfiguration
    case unexpectedEvent(String)
    case serverRejected

    var errorDescription: String? {
        switch self {
        case .usage:
            return "用法：swift scripts/verify-asr-realtime-protocol.swift --config <model-config.json>"
        case .invalidConfiguration:
            return "ASR 配置不完整或 Base URL 无效"
        case .unexpectedEvent(let type):
            return "未收到预期事件，最后事件类型：\(type)"
        case .serverRejected:
            return "服务端拒绝了 ASR 会话配置"
        }
    }
}

private struct EventEnvelope: Decodable {
    let type: String
}

private func elapsedMilliseconds(since start: ContinuousClock.Instant) -> Int64 {
    let duration = start.duration(to: .now)
    return Int64(duration.components.seconds) * 1_000
        + Int64(duration.components.attoseconds / 1_000_000_000_000_000)
}

private func messageData(_ message: URLSessionWebSocketTask.Message) throws -> Data {
    switch message {
    case .data(let data):
        return data
    case .string(let text):
        return Data(text.utf8)
    @unknown default:
        throw ProbeError.unexpectedEvent("unknown-frame")
    }
}

private func receive(
    _ task: URLSessionWebSocketTask,
    until expectedType: String,
    observedTypes: inout [String]
) async throws {
    for _ in 0..<20 {
        let message = try await task.receive()
        let envelope = try JSONDecoder().decode(EventEnvelope.self, from: messageData(message))
        observedTypes.append(envelope.type)
        if envelope.type == "error" {
            throw ProbeError.serverRejected
        }
        if envelope.type == expectedType {
            return
        }
    }
    throw ProbeError.unexpectedEvent(observedTypes.last ?? "none")
}

private func encodedText(_ object: [String: Any]) throws -> String {
    let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    return String(decoding: data, as: UTF8.self)
}

private func runProbe(configPath: String) async throws {
    let configData = try Data(contentsOf: URL(fileURLWithPath: configPath))
    let configuration = try JSONDecoder().decode(LocalModelConfiguration.self, from: configData).asr
    guard
        !configuration.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        !configuration.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        var components = URLComponents(string: configuration.baseURL),
        components.scheme?.lowercased() == "wss",
        components.host != nil
    else {
        throw ProbeError.invalidConfiguration
    }

    components.queryItems = (components.queryItems ?? []).filter { $0.name != "model" }
        + [URLQueryItem(name: "model", value: configuration.model)]
    guard let url = components.url else { throw ProbeError.invalidConfiguration }

    var request = URLRequest(url: url, timeoutInterval: 12)
    request.setValue("Bearer \(configuration.apiKey)", forHTTPHeaderField: "Authorization")
    request.setValue("realtime=v1", forHTTPHeaderField: "OpenAI-Beta")
    request.setValue("VoiceInput-Protocol-Probe/1", forHTTPHeaderField: "User-Agent")

    let sessionConfiguration = URLSessionConfiguration.ephemeral
    sessionConfiguration.timeoutIntervalForRequest = 12
    sessionConfiguration.timeoutIntervalForResource = 12
    let session = URLSession(configuration: sessionConfiguration)
    let task = session.webSocketTask(with: request)
    let startedAt = ContinuousClock.now
    var observedTypes: [String] = []

    print("API-001 输入：model=\(configuration.model) host=\(url.host ?? "unknown") path=\(url.path)")
    print("API-001 预期：session.created -> session.updated -> session.finished")

    task.resume()
    defer {
        task.cancel(with: .normalClosure, reason: nil)
        session.invalidateAndCancel()
    }

    let createdAt = ContinuousClock.now
    try await receive(task, until: "session.created", observedTypes: &observedTypes)
    print("✓ API-001 session.created（\(elapsedMilliseconds(since: createdAt)) ms）")

    let sessionUpdate = try encodedText([
        "event_id": UUID().uuidString,
        "type": "session.update",
        "session": [
            "input_audio_format": "pcm",
            "sample_rate": 16_000,
            "input_audio_transcription": ["language": "zh"],
            "turn_detection": NSNull(),
        ],
    ])
    let updatedAt = ContinuousClock.now
    try await task.send(.string(sessionUpdate))
    try await receive(task, until: "session.updated", observedTypes: &observedTypes)
    print("✓ API-001 session.updated（\(elapsedMilliseconds(since: updatedAt)) ms）")

    let finish = try encodedText([
        "event_id": UUID().uuidString,
        "type": "session.finish",
    ])
    let finishedAt = ContinuousClock.now
    try await task.send(.string(finish))
    try await receive(task, until: "session.finished", observedTypes: &observedTypes)
    print("✓ API-001 session.finished（\(elapsedMilliseconds(since: finishedAt)) ms）")
    print("✓ API-001 实际事件：\(observedTypes.joined(separator: " -> "))")
    print("✓ API-001 通过，总耗时 \(elapsedMilliseconds(since: startedAt)) ms；未输出密钥、音频或转写正文")
}

let arguments = Array(CommandLine.arguments.dropFirst())
guard arguments.count == 2, arguments[0] == "--config" else {
    fputs("✗ API-001 \(ProbeError.usage.localizedDescription)\n", stderr)
    exit(2)
}

Task {
    do {
        try await runProbe(configPath: arguments[1])
        exit(0)
    } catch {
        fputs("✗ API-001 \(error.localizedDescription)\n", stderr)
        exit(1)
    }
}

dispatchMain()
