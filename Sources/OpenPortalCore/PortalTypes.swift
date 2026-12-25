import Foundation

public enum PortalEdge: String, Codable, CaseIterable, Sendable {
    case left
    case right
}

public enum PortalEffect: String, Codable, CaseIterable, Sendable {
    case rainbow
    case space
    case retro
    case volcano

    public var title: String {
        switch self {
        case .rainbow: return "Rainbow"
        case .space: return "Space"
        case .retro: return "Retro Portal"
        case .volcano: return "Volcano"
        }
    }

    public var subtitle: String {
        switch self {
        case .rainbow: return "A wave of light"
        case .space: return "Through the cosmos"
        case .retro: return "Into the retro"
        case .volcano: return "Feel the heat"
        }
    }
}

public enum IslandStyle: String, Codable, CaseIterable, Sendable {
    case liquidGlass
    case dark
    case light

    public var title: String {
        switch self {
        case .liquidGlass: return "Liquid Glass"
        case .dark: return "Dark"
        case .light: return "Light"
        }
    }
}

public enum IslandAlignment: String, Codable, CaseIterable, Sendable {
    case automatic
    case notch
    case pill
}

public enum TransferPhase: String, Codable, Sendable {
    case idle
    case discovering
    case connecting
    case pairing
    case transferring
    case verifying
    case completed
    case failed
    case cancelled
}

public struct TransferProgress: Equatable, Sendable {
    public var phase: TransferPhase
    public var bytesTransferred: Int64
    public var totalBytes: Int64
    public var fileName: String
    public var errorMessage: String?

    public init(
        phase: TransferPhase = .idle,
        bytesTransferred: Int64 = 0,
        totalBytes: Int64 = 0,
        fileName: String = "",
        errorMessage: String? = nil
    ) {
        self.phase = phase
        self.bytesTransferred = bytesTransferred
        self.totalBytes = totalBytes
        self.fileName = fileName
        self.errorMessage = errorMessage
    }

    public var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1, Double(bytesTransferred) / Double(totalBytes))
    }
}

public enum OpenPortalError: Error, Equatable, LocalizedError {
    case invalidFrame
    case unsupportedVersion(UInt8)
    case payloadTooLarge(Int)
    case checksumMismatch
    case pairingRejected
    case pairingRequired
    case invalidPIN
    case untrustedPeer
    case ioFailure(String)
    case protocolViolation(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .invalidFrame: return "The peer sent a malformed frame."
        case .unsupportedVersion(let version): return "Unsupported protocol version \(version)."
        case .payloadTooLarge(let size): return "Frame payload of \(size) bytes exceeds the limit."
        case .checksumMismatch: return "SHA-256 integrity check failed."
        case .pairingRejected: return "Pairing was rejected."
        case .pairingRequired: return "This device is not paired yet."
        case .invalidPIN: return "The pairing PIN did not match."
        case .untrustedPeer: return "The peer is not trusted."
        case .ioFailure(let message): return message
        case .protocolViolation(let message): return message
        case .cancelled: return "The transfer was cancelled."
        }
    }
}

public enum OpenPortalBonjour {
    public static let serviceType = "_openportal._tcp"
    public static let protocolVersion: UInt8 = 1
    public static let chunkSize = 64 * 1024
    public static let maxPayloadSize = 1024 * 1024
}
