import Foundation

public struct LocalIPCRequest: Codable, Sendable {
    public var command: String
    public var path: String?

    public init(command: String, path: String? = nil) {
        self.command = command
        self.path = path
    }
}

public struct LocalIPCResponse: Codable, Sendable {
    public var ok: Bool
    public var message: String

    public init(ok: Bool, message: String) {
        self.ok = ok
        self.message = message
    }
}

public enum LocalIPC {
    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        var data = try JSONEncoder().encode(value)
        data.append(0x0A)
        return data
    }

    public static func decodeRequest(_ data: Data) throws -> LocalIPCRequest {
        try JSONDecoder().decode(LocalIPCRequest.self, from: data)
    }
}
