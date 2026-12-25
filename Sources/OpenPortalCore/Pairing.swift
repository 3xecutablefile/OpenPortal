import Foundation
import Security

public struct PairedDevice: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var platform: String
    public var trustToken: String
    public var pairedAt: Date

    public init(id: String, name: String, platform: String, trustToken: String, pairedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.platform = platform
        self.trustToken = trustToken
        self.pairedAt = pairedAt
    }
}

public enum PairingPIN {
    public static func generate() -> String {
        var value: UInt32 = 0
        let status = SecRandomCopyBytes(kSecRandomDefault, MemoryLayout<UInt32>.size, &value)
        if status != errSecSuccess {
            value = UInt32.random(in: 0...9999)
        }
        return String(format: "%04d", value % 10000)
    }

    public static func isValidFormat(_ pin: String) -> Bool {
        pin.count == 4 && pin.allSatisfy(\.isNumber)
    }

    public static func matches(_ submitted: String, expected: String) -> Bool {
        guard isValidFormat(submitted), isValidFormat(expected) else { return false }
        return submitted == expected
    }
}

public enum TrustToken {
    public static func generate() -> String {
        var bytes = [UInt8](repeating: 0, count: 16)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        if status != errSecSuccess {
            return UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }
}

public final class PairingStore {
    public let fileURL: URL
    private var devices: [PairedDevice]

    public init(fileURL: URL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode([PairedDevice].self, from: data) {
            self.devices = decoded
        } else {
            self.devices = []
        }
    }

    public func all() -> [PairedDevice] {
        devices.sorted { $0.pairedAt > $1.pairedAt }
    }

    public func device(id: String) -> PairedDevice? {
        devices.first { $0.id == id }
    }

    public func isTrusted(deviceID: String, token: String) -> Bool {
        guard let device = device(id: deviceID) else { return false }
        return device.trustToken == token
    }

    @discardableResult
    public func trust(id: String, name: String, platform: String, token: String = TrustToken.generate()) throws -> PairedDevice {
        let record = PairedDevice(id: id, name: name, platform: platform, trustToken: token)
        devices.removeAll { $0.id == id }
        devices.append(record)
        try persist()
        return record
    }

    public func revoke(id: String) throws {
        devices.removeAll { $0.id == id }
        try persist()
    }

    public func revokeAll() throws {
        devices.removeAll()
        try persist()
    }

    private func persist() throws {
        let folder = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(devices)
        try data.write(to: fileURL, options: .atomic)
    }
}
