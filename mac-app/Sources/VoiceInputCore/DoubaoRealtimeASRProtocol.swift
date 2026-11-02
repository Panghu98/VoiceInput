import Foundation
import zlib

public enum DoubaoASRProtocolError: Error, Equatable, LocalizedError {
    case compressionFailure(Int32)
    case decompressionFailure(Int32)
    case outputTooLarge
    case truncatedFrame
    case invalidHeader
    case invalidPayload
    case unsupportedCompression(UInt8)
    case unsupportedMessageType(UInt8)

    public var errorDescription: String? {
        switch self {
        case .compressionFailure: "豆包 ASR 请求压缩失败"
        case .decompressionFailure: "豆包 ASR 响应解压失败"
        case .outputTooLarge: "豆包 ASR 响应超过安全大小限制"
        case .truncatedFrame: "豆包 ASR 返回了不完整的数据帧"
        case .invalidHeader: "豆包 ASR 返回了无效的数据帧头"
        case .invalidPayload: "豆包 ASR 返回了无法解析的响应"
        case .unsupportedCompression: "豆包 ASR 使用了不支持的压缩格式"
        case .unsupportedMessageType: "豆包 ASR 返回了不支持的消息类型"
        }
    }
}

public enum DoubaoGzip {
    private static let bufferSize = 16 * 1024
    private static let maximumDecompressedSize = 16 * 1024 * 1024

    public static func compress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let initialized = deflateInit2_(
            &stream,
            Z_DEFAULT_COMPRESSION,
            Z_DEFLATED,
            15 + 16,
            8,
            Z_DEFAULT_STRATEGY,
            zlibVersion(),
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initialized == Z_OK else {
            throw DoubaoASRProtocolError.compressionFailure(initialized)
        }
        defer { deflateEnd(&stream) }

        var output = Data()
        var finalStatus = Int32(Z_OK)
        data.withUnsafeBytes { inputBuffer in
            stream.next_in = UnsafeMutablePointer<Bytef>(
                mutating: inputBuffer.bindMemory(to: Bytef.self).baseAddress
            )
            stream.avail_in = uInt(inputBuffer.count)

            repeat {
                var chunk = [UInt8](repeating: 0, count: bufferSize)
                let produced = chunk.withUnsafeMutableBytes { outputBuffer -> Int in
                    stream.next_out = outputBuffer.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(outputBuffer.count)
                    finalStatus = deflate(&stream, Z_FINISH)
                    return outputBuffer.count - Int(stream.avail_out)
                }
                output.append(contentsOf: chunk.prefix(produced))
            } while finalStatus == Z_OK
        }
        guard finalStatus == Z_STREAM_END else {
            throw DoubaoASRProtocolError.compressionFailure(finalStatus)
        }
        return output
    }

    public static func decompress(_ data: Data) throws -> Data {
        var stream = z_stream()
        let initialized = inflateInit2_(
            &stream,
            15 + 32,
            zlibVersion(),
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initialized == Z_OK else {
            throw DoubaoASRProtocolError.decompressionFailure(initialized)
        }
        defer { inflateEnd(&stream) }

        var output = Data()
        var finalStatus = Int32(Z_OK)
        try data.withUnsafeBytes { inputBuffer in
            stream.next_in = UnsafeMutablePointer<Bytef>(
                mutating: inputBuffer.bindMemory(to: Bytef.self).baseAddress
            )
            stream.avail_in = uInt(inputBuffer.count)

            repeat {
                var chunk = [UInt8](repeating: 0, count: bufferSize)
                let produced = chunk.withUnsafeMutableBytes { outputBuffer -> Int in
                    stream.next_out = outputBuffer.bindMemory(to: Bytef.self).baseAddress
                    stream.avail_out = uInt(outputBuffer.count)
                    finalStatus = inflate(&stream, Z_NO_FLUSH)
                    return outputBuffer.count - Int(stream.avail_out)
                }
                output.append(contentsOf: chunk.prefix(produced))
                guard output.count <= maximumDecompressedSize else {
                    throw DoubaoASRProtocolError.outputTooLarge
                }
            } while finalStatus == Z_OK
        }
        guard finalStatus == Z_STREAM_END else {
            throw DoubaoASRProtocolError.decompressionFailure(finalStatus)
        }
        return output
    }
}

public enum DoubaoASRFrameBuilder {
    public static func initialRequest() throws -> Data {
        let body: [String: Any] = [
            "user": ["uid": "voiceinput"],
            "audio": [
                "format": "pcm",
                "codec": "raw",
                "rate": 16_000,
                "bits": 16,
                "channel": 1,
            ],
            "request": [
                "model_name": "bigmodel",
                "enable_nonstream": true,
                "enable_itn": true,
                "enable_punc": true,
                "show_utterances": true,
                "result_type": "full",
            ],
        ]
        let json = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
        return try frame(header: [0x11, 0x10, 0x11, 0x00], payload: DoubaoGzip.compress(json))
    }

    public static func audioPacket(_ pcmData: Data, isFinal: Bool) throws -> Data {
        let flags: UInt8 = isFinal ? 0x02 : 0x00
        return try frame(
            header: [0x11, 0x20 | flags, 0x01, 0x00],
            payload: DoubaoGzip.compress(pcmData)
        )
    }

    private static func frame(header: [UInt8], payload: Data) throws -> Data {
        guard header.count == 4, payload.count <= Int(UInt32.max) else {
            throw DoubaoASRProtocolError.invalidPayload
        }
        var data = Data(header)
        data.appendBigEndian(UInt32(payload.count))
        data.append(payload)
        return data
    }
}

public enum DoubaoASRServerEvent: Equatable, Sendable {
    case ready
    case partial(String)
    case completed(String)
    case failed(code: UInt32, message: String)
}

public enum DoubaoASRFrameParser {
    public static func parse(_ data: Data) throws -> DoubaoASRServerEvent {
        try parseResponse(data).event
    }

    public struct Response: Sendable {
        public let event: DoubaoASRServerEvent
        public let audioDurationMilliseconds: Double?
    }

    public static func parseResponse(_ data: Data) throws -> Response {
        let bytes = [UInt8](data)
        guard bytes.count >= 4 else { throw DoubaoASRProtocolError.truncatedFrame }
        guard bytes[0] >> 4 == 0x01 else { throw DoubaoASRProtocolError.invalidHeader }
        let headerSize = Int(bytes[0] & 0x0f) * 4
        guard headerSize >= 4, bytes.count >= headerSize else {
            throw DoubaoASRProtocolError.invalidHeader
        }

        let messageType = bytes[1] >> 4
        let flags = bytes[1] & 0x0f
        let compression = bytes[2] & 0x0f
        switch messageType {
        case 0x09:
            return try parseServerResponse(bytes, headerSize: headerSize, flags: flags, compression: compression)
        case 0x0f:
            return Response(event: try parseErrorResponse(bytes, headerSize: headerSize), audioDurationMilliseconds: nil)
        default:
            throw DoubaoASRProtocolError.unsupportedMessageType(messageType)
        }
    }

    private static func parseServerResponse(
        _ bytes: [UInt8],
        headerSize: Int,
        flags: UInt8,
        compression: UInt8
    ) throws -> Response {
        var offset = headerSize
        if flags == 0x01 || flags == 0x03 {
            guard bytes.count >= offset + 4 else { throw DoubaoASRProtocolError.truncatedFrame }
            offset += 4
        }
        let payload = try sizedPayload(bytes, offset: &offset)
        let decoded: Data
        switch compression {
        case 0x00: decoded = payload
        case 0x01: decoded = try DoubaoGzip.decompress(payload)
        default: throw DoubaoASRProtocolError.unsupportedCompression(compression)
        }
        guard let object = try JSONSerialization.jsonObject(with: decoded) as? [String: Any] else {
            throw DoubaoASRProtocolError.invalidPayload
        }
        let text = resultText(from: object) ?? ""
        struct Metadata: Decodable {
            struct Audio: Decodable { let duration: Double }
            let audio_info: Audio
        }
        let duration = (try? JSONDecoder().decode(Metadata.self, from: decoded))?.audio_info.duration
        let validDuration = duration.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
        if flags == 0x02 || flags == 0x03 {
            return Response(event: .completed(text), audioDurationMilliseconds: validDuration)
        }
        return Response(event: text.isEmpty ? .ready : .partial(text), audioDurationMilliseconds: validDuration)
    }

    private static func parseErrorResponse(
        _ bytes: [UInt8],
        headerSize: Int
    ) throws -> DoubaoASRServerEvent {
        var offset = headerSize
        let code = try readUInt32(bytes, offset: &offset)
        let messageSize = try readUInt32(bytes, offset: &offset)
        guard bytes.count >= offset + Int(messageSize) else {
            throw DoubaoASRProtocolError.truncatedFrame
        }
        let messageData = Data(bytes[offset..<(offset + Int(messageSize))])
        guard let message = String(data: messageData, encoding: .utf8) else {
            throw DoubaoASRProtocolError.invalidPayload
        }
        return .failed(code: code, message: message)
    }

    private static func sizedPayload(_ bytes: [UInt8], offset: inout Int) throws -> Data {
        let size = try readUInt32(bytes, offset: &offset)
        guard bytes.count >= offset + Int(size) else {
            throw DoubaoASRProtocolError.truncatedFrame
        }
        return Data(bytes[offset..<(offset + Int(size))])
    }

    private static func readUInt32(_ bytes: [UInt8], offset: inout Int) throws -> UInt32 {
        guard bytes.count >= offset + 4 else { throw DoubaoASRProtocolError.truncatedFrame }
        let value = (UInt32(bytes[offset]) << 24)
            | (UInt32(bytes[offset + 1]) << 16)
            | (UInt32(bytes[offset + 2]) << 8)
            | UInt32(bytes[offset + 3])
        offset += 4
        return value
    }

    private static func resultText(from object: [String: Any]) -> String? {
        if let result = object["result"] as? [String: Any] {
            return result["text"] as? String
        }
        if let results = object["result"] as? [[String: Any]] {
            return results.compactMap { $0["text"] as? String }.last
        }
        return nil
    }
}

public enum DoubaoRealtimeASRSendAction: Equatable, Sendable {
    case audio(Data, isFinal: Bool)
}

public struct DoubaoRealtimeASRSendGate: Sendable {
    // An upper bound for one packet, never a minimum amount to accumulate.
    private let packetSize: Int
    private var pendingPackets: [Data] = []
    private var isSessionReady = false
    private var isFinishRequested = false

    public init(packetSize: Int = 3_200) {
        self.packetSize = max(packetSize, 1)
    }

    public mutating func append(_ data: Data) -> [DoubaoRealtimeASRSendAction] {
        guard !isFinishRequested, !data.isEmpty else { return [] }
        var offset = data.startIndex
        while offset < data.endIndex {
            let end = min(offset + packetSize, data.endIndex)
            pendingPackets.append(Data(data[offset..<end]))
            offset = end
        }
        return isSessionReady ? drain() : []
    }

    public mutating func markSessionReady() -> [DoubaoRealtimeASRSendAction] {
        guard !isSessionReady else { return [] }
        isSessionReady = true
        return isFinishRequested ? finishActions() : drain()
    }

    public mutating func requestFinish() -> [DoubaoRealtimeASRSendAction] {
        guard !isFinishRequested else { return [] }
        isFinishRequested = true
        return isSessionReady ? finishActions() : []
    }

    private mutating func drain() -> [DoubaoRealtimeASRSendAction] {
        let actions = pendingPackets.map { DoubaoRealtimeASRSendAction.audio($0, isFinal: false) }
        pendingPackets.removeAll(keepingCapacity: true)
        return actions
    }

    private mutating func finishActions() -> [DoubaoRealtimeASRSendAction] {
        // All actual audio is already sent in order. A separate empty terminal
        // payload ends the stream without retaining, repeating or adding samples.
        drain() + [.audio(Data(), isFinal: true)]
    }
}

public enum DoubaoASRSessionOutcome: Equatable, Sendable {
    case ready
    case transcript(String)
    case completed(String)
    case failed
    case ignored
}

public enum DoubaoASRSessionDecision {
    public static func decision(for event: DoubaoASRServerEvent) -> DoubaoASRSessionOutcome {
        switch event {
        case .ready:
            return .ready
        case .partial(let text):
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? .ignored
                : .transcript(text)
        case .completed(let text):
            return text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? .failed
                : .completed(text)
        case .failed:
            return .failed
        }
    }
}

private extension Data {
    mutating func appendBigEndian(_ value: UInt32) {
        append(contentsOf: [
            UInt8((value >> 24) & 0xff),
            UInt8((value >> 16) & 0xff),
            UInt8((value >> 8) & 0xff),
            UInt8(value & 0xff),
        ])
    }
}
