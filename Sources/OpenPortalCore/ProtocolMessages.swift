import Foundation

public struct HelloMessage: Codable, Equatable, Sendable {
    public var deviceID: String
    public var deviceName: String
    public var platform: String
    public var protocolVersion: Int

    public init(deviceID: String, deviceName: String, platform: String, protocolVersion: Int = Int(OpenPortalBonjour.protocolVersion)) {
        self.deviceID = deviceID
        self.deviceName = deviceName
        self.platform = platform
        self.protocolVersion = protocolVersion
    }
}

public struct PairOfferMessage: Codable, Equatable, Sendable {
    public var requiresPIN: Bool
    public var deviceName: String

    public init(requiresPIN: Bool = true, deviceName: String) {
        self.requiresPIN = requiresPIN
        self.deviceName = deviceName
    }
}

public struct PairSubmitMessage: Codable, Equatable, Sendable {
    public var pin: String

    public init(pin: String) {
        self.pin = pin
    }
}

public struct PairResultMessage: Codable, Equatable, Sendable {
    public var accepted: Bool
    public var trustToken: String?
    public var reason: String?

    public init(accepted: Bool, trustToken: String? = nil, reason: String? = nil) {
        self.accepted = accepted
        self.trustToken = trustToken
        self.reason = reason
    }
}

public struct TrustHelloMessage: Codable, Equatable, Sendable {
    public var deviceID: String
    public var trustToken: String

    public init(deviceID: String, trustToken: String) {
        self.deviceID = deviceID
        self.trustToken = trustToken
    }
}

public struct FileStartMessage: Codable, Equatable, Sendable {
    public var transferID: String
    public var fileName: String
    public var mimeType: String
    public var byteCount: Int64

    public init(transferID: String = UUID().uuidString, fileName: String, mimeType: String, byteCount: Int64) {
        self.transferID = transferID
        self.fileName = fileName
        self.mimeType = mimeType
        self.byteCount = byteCount
    }
}

public struct FileEndMessage: Codable, Equatable, Sendable {
    public var transferID: String
    public var sha256: String

    public init(transferID: String, sha256: String) {
        self.transferID = transferID
        self.sha256 = sha256
    }
}

public struct FileAckMessage: Codable, Equatable, Sendable {
    public var transferID: String
    public var ok: Bool
    public var reason: String?

    public init(transferID: String, ok: Bool, reason: String? = nil) {
        self.transferID = transferID
        self.ok = ok
        self.reason = reason
    }
}

public struct ErrorMessage: Codable, Equatable, Sendable {
    public var message: String

    public init(message: String) {
        self.message = message
    }
}
