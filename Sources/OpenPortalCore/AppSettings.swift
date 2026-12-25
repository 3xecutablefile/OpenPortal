import Foundation

public struct AppSettings: Codable, Equatable, Sendable {
    public var launchAtLogin: Bool
    public var portalEnabled: Bool
    public var portalEdge: PortalEdge
    public var portalEffect: PortalEffect
    public var stackCap: Int
    public var islandEnabled: Bool
    public var islandStyle: IslandStyle
    public var islandAlignment: IslandAlignment
    public var nowPlayingEnabled: Bool
    public var batteryEnabled: Bool
    public var bluetoothEnabled: Bool
    public var hapticsEnabled: Bool
    public var roundedCornersEnabled: Bool
    public var deviceName: String
    public var deviceID: String

    public init(
        launchAtLogin: Bool = false,
        portalEnabled: Bool = true,
        portalEdge: PortalEdge = .right,
        portalEffect: PortalEffect = .rainbow,
        stackCap: Int = 20,
        islandEnabled: Bool = true,
        islandStyle: IslandStyle = .liquidGlass,
        islandAlignment: IslandAlignment = .automatic,
        nowPlayingEnabled: Bool = true,
        batteryEnabled: Bool = true,
        bluetoothEnabled: Bool = false,
        hapticsEnabled: Bool = false,
        roundedCornersEnabled: Bool = false,
        deviceName: String = "Mac",
        deviceID: String = UUID().uuidString
    ) {
        self.launchAtLogin = launchAtLogin
        self.portalEnabled = portalEnabled
        self.portalEdge = portalEdge
        self.portalEffect = portalEffect
        self.stackCap = max(1, min(stackCap, 40))
        self.islandEnabled = islandEnabled
        self.islandStyle = islandStyle
        self.islandAlignment = islandAlignment
        self.nowPlayingEnabled = nowPlayingEnabled
        self.batteryEnabled = batteryEnabled
        self.bluetoothEnabled = bluetoothEnabled
        self.hapticsEnabled = hapticsEnabled
        self.roundedCornersEnabled = roundedCornersEnabled
        self.deviceName = deviceName
        self.deviceID = deviceID
    }

    public static let `default` = AppSettings()

    public mutating func clamp() {
        stackCap = max(1, min(stackCap, 40))
        if deviceID.isEmpty {
            deviceID = UUID().uuidString
        }
        if deviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            deviceName = "Mac"
        }
    }
}

public final class SettingsStore {
    public let fileURL: URL
    public private(set) var settings: AppSettings

    public init(fileURL: URL, defaults: AppSettings = .default) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           var decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            decoded.clamp()
            self.settings = decoded
        } else {
            self.settings = defaults
        }
    }

    public func update(_ mutate: (inout AppSettings) -> Void) throws {
        var next = settings
        mutate(&next)
        next.clamp()
        settings = next
        try persist()
    }

    public func replace(_ settings: AppSettings) throws {
        var next = settings
        next.clamp()
        self.settings = next
        try persist()
    }

    public func persist() throws {
        let folder = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(settings)
        try data.write(to: fileURL, options: .atomic)
    }
}

public enum AppPaths {
    public static func applicationSupport(fileManager: FileManager = .default) throws -> URL {
        let root = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        ).appendingPathComponent("OpenPortal", isDirectory: true)
        try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    public static func settingsURL() throws -> URL {
        try applicationSupport().appendingPathComponent("settings.json")
    }

    public static func pairingURL() throws -> URL {
        try applicationSupport().appendingPathComponent("paired-devices.json")
    }

    public static func stackDirectory() throws -> URL {
        let url = try applicationSupport().appendingPathComponent("Stack", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static func incomingDirectory() throws -> URL {
        let url = try applicationSupport().appendingPathComponent("Incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static func ipcSocketURL() throws -> URL {
        try applicationSupport().appendingPathComponent("ipc.sock")
    }
}
