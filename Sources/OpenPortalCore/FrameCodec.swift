import Foundation

public enum FrameType: UInt8, Sendable {
    case hello = 1
    case pairOffer = 2
    case pairSubmit = 3
    case pairResult = 4
    case trustHello = 5
    case fileStart = 10
    case fileChunk = 11
    case fileEnd = 12
    case fileAck = 13
    case error = 20
    case ping = 30
    case pong = 31
}

public struct Frame: Equatable, Sendable {
    public var version: UInt8
    public var type: FrameType
    public var flags: UInt8
    public var payload: Data

    public init(version: UInt8 = OpenPortalBonjour.protocolVersion, type: FrameType, flags: UInt8 = 0, payload: Data = Data()) {
        self.version = version
        self.type = type
        self.flags = flags
        self.payload = payload
    }
}

public enum FrameCodec {
    public static let magic = Data([0x4F, 0x50, 0x52, 0x54]) // OPRT
    public static let headerSize = 12

    public static func encode(_ frame: Frame) throws -> Data {
        if frame.payload.count > OpenPortalBonjour.maxPayloadSize {
            throw OpenPortalError.payloadTooLarge(frame.payload.count)
        }
        var data = Data()
        data.reserveCapacity(headerSize + frame.payload.count)
        data.append(magic)
        data.append(frame.version)
        data.append(frame.type.rawValue)
        data.append(frame.flags)
        data.append(0)
        var length = UInt32(frame.payload.count).bigEndian
        withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
        data.append(frame.payload)
        return data
    }

    public static func decodeHeader(_ header: Data) throws -> (version: UInt8, type: FrameType, flags: UInt8, length: Int) {
        guard header.count >= headerSize else { throw OpenPortalError.invalidFrame }
        guard header.prefix(4) == magic else { throw OpenPortalError.invalidFrame }
        let version = header[4]
        guard version == OpenPortalBonjour.protocolVersion else {
            throw OpenPortalError.unsupportedVersion(version)
        }
        guard let type = FrameType(rawValue: header[5]) else { throw OpenPortalError.invalidFrame }
        let flags = header[6]
        let length = header.subdata(in: 8..<12).withUnsafeBytes { ptr -> UInt32 in
            ptr.load(as: UInt32.self).bigEndian
        }
        if Int(length) > OpenPortalBonjour.maxPayloadSize {
            throw OpenPortalError.payloadTooLarge(Int(length))
        }
        return (version, type, flags, Int(length))
    }
}

public final class FrameParser {
    private var buffer = Data()

    public init() {}

    public func append(_ data: Data) throws -> [Frame] {
        buffer.append(data)
        var frames: [Frame] = []
        while true {
            if buffer.count < FrameCodec.headerSize { break }
            let header = buffer.prefix(FrameCodec.headerSize)
            let decoded = try FrameCodec.decodeHeader(Data(header))
            let total = FrameCodec.headerSize + decoded.length
            if buffer.count < total { break }
            let payload = buffer.subdata(in: FrameCodec.headerSize..<total)
            frames.append(Frame(version: decoded.version, type: decoded.type, flags: decoded.flags, payload: payload))
            buffer.removeSubrange(0..<total)
        }
        return frames
    }

    public func reset() {
        buffer.removeAll(keepingCapacity: true)
    }
}

public enum MessageCodec {
    public static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()

    public static let decoder = JSONDecoder()

    public static func encode<T: Encodable>(_ value: T, type: FrameType) throws -> Frame {
        Frame(type: type, payload: try encoder.encode(value))
    }

    public static func decode<T: Decodable>(_ type: T.Type, from frame: Frame) throws -> T {
        try decoder.decode(type, from: frame.payload)
    }
}
