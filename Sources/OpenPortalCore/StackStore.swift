import Foundation

public struct StackItem: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var fileName: String
    public var mimeType: String
    public var fileURL: URL
    public var thumbnailURL: URL
    public var byteCount: Int64
    public var sha256: String
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        fileName: String,
        mimeType: String,
        fileURL: URL,
        thumbnailURL: URL,
        byteCount: Int64,
        sha256: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.fileName = fileName
        self.mimeType = mimeType
        self.fileURL = fileURL
        self.thumbnailURL = thumbnailURL
        self.byteCount = byteCount
        self.sha256 = sha256
        self.createdAt = createdAt
    }
}

public final class StackStore {
    public let directory: URL
    public private(set) var cap: Int
    public private(set) var items: [StackItem] = []
    private let indexURL: URL

    public init(directory: URL, cap: Int = 20) {
        self.directory = directory
        self.cap = max(1, cap)
        self.indexURL = directory.appendingPathComponent("index.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        load()
    }

    public func setCap(_ cap: Int) {
        self.cap = max(1, cap)
        trimIfNeeded()
        persist()
    }

    @discardableResult
    public func ingest(
        fileAt sourceURL: URL,
        fileName: String? = nil,
        mimeType: String? = nil,
        sha256: String? = nil
    ) throws -> StackItem {
        let id = UUID()
        let name = fileName ?? sourceURL.lastPathComponent
        let ext = sourceURL.pathExtension
        let storedName = ext.isEmpty ? id.uuidString : "\(id.uuidString).\(ext)"
        let storedURL = directory.appendingPathComponent(storedName)
        try ChunkedFileIO.writeAtomically(from: sourceURL, to: storedURL)
        let thumbURL = directory.appendingPathComponent("\(id.uuidString).thumb.png")
        try ThumbnailDownsampler.writeThumbnail(from: storedURL, to: thumbURL)
        let values = try storedURL.resourceValues(forKeys: [.fileSizeKey])
        let size = Int64(values.fileSize ?? 0)
        let digest = try sha256 ?? SHA256Hasher.hexDigest(ofFile: storedURL)
        let item = StackItem(
            id: id,
            fileName: name,
            mimeType: mimeType ?? mimeTypeForExtension(ext),
            fileURL: storedURL,
            thumbnailURL: thumbURL,
            byteCount: size,
            sha256: digest
        )
        items.insert(item, at: 0)
        trimIfNeeded()
        persist()
        return item
    }

    public func remove(id: UUID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        let item = items.remove(at: index)
        deleteFiles(for: item)
        persist()
    }

    public func clear() {
        for item in items {
            deleteFiles(for: item)
        }
        items.removeAll()
        persist()
    }

    public func item(id: UUID) -> StackItem? {
        items.first { $0.id == id }
    }

    private func trimIfNeeded() {
        while items.count > cap {
            let dropped = items.removeLast()
            deleteFiles(for: dropped)
        }
    }

    private func deleteFiles(for item: StackItem) {
        try? FileManager.default.removeItem(at: item.fileURL)
        try? FileManager.default.removeItem(at: item.thumbnailURL)
    }

    private func persist() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(items) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: indexURL),
              let decoded = try? JSONDecoder().decode([StackItem].self, from: data) else {
            items = []
            return
        }
        items = decoded.filter { FileManager.default.fileExists(atPath: $0.fileURL.path) }
        trimIfNeeded()
    }

    private func mimeTypeForExtension(_ ext: String) -> String {
        switch ext.lowercased() {
        case "jpg", "jpeg": return "image/jpeg"
        case "png": return "image/png"
        case "gif": return "image/gif"
        case "heic": return "image/heic"
        case "webp": return "image/webp"
        case "pdf": return "application/pdf"
        case "txt": return "text/plain"
        case "mov": return "video/quicktime"
        case "mp4": return "video/mp4"
        default: return "application/octet-stream"
        }
    }
}
