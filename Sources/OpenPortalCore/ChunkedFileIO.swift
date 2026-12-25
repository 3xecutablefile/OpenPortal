import Foundation

public enum ChunkedFileIO {
    public static func stream(
        file url: URL,
        chunkSize: Int = OpenPortalBonjour.chunkSize,
        onChunk: (Data) throws -> Void
    ) throws -> (byteCount: Int64, sha256: String) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256Hasher()
        while true {
            let chunk = try handle.read(upToCount: chunkSize) ?? Data()
            if chunk.isEmpty { break }
            hasher.update(chunk)
            try onChunk(chunk)
        }
        return (hasher.byteCount, hasher.hexDigest())
    }

    public static func writeAtomically(from source: URL, to destination: URL) throws {
        let folder = destination.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
    }
}

public final class ChunkedFileWriter {
    public let url: URL
    private let handle: FileHandle
    private var hasher = SHA256Hasher()
    public private(set) var expectedSize: Int64
    public private(set) var bytesWritten: Int64 = 0

    public init(url: URL, expectedSize: Int64) throws {
        self.url = url
        self.expectedSize = expectedSize
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: url.path, contents: nil)
        self.handle = try FileHandle(forWritingTo: url)
    }

    public func append(_ data: Data) throws {
        try handle.write(contentsOf: data)
        hasher.update(data)
        bytesWritten += Int64(data.count)
        if expectedSize > 0 && bytesWritten > expectedSize {
            throw OpenPortalError.protocolViolation("Received more bytes than declared.")
        }
    }

    public func finish(expectedSHA256: String) throws -> String {
        try handle.close()
        if expectedSize > 0 && bytesWritten != expectedSize {
            throw OpenPortalError.protocolViolation("Byte count \(bytesWritten) did not match declared size \(expectedSize).")
        }
        let digest = hasher.hexDigest()
        if digest.caseInsensitiveCompare(expectedSHA256) != .orderedSame {
            throw OpenPortalError.checksumMismatch
        }
        return digest
    }

    public func abort() {
        try? handle.close()
        try? FileManager.default.removeItem(at: url)
    }
}
