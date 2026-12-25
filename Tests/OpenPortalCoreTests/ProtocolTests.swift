import XCTest
@testable import OpenPortalCore

final class ProtocolTests: XCTestCase {
    func testFrameRoundTrip() throws {
        let payload = Data("hello-portal".utf8)
        let frame = Frame(type: .fileChunk, payload: payload)
        let encoded = try FrameCodec.encode(frame)
        let parser = FrameParser()
        let decoded = try parser.append(encoded)
        XCTAssertEqual(decoded, [frame])
    }

    func testParserHandlesSplitPackets() throws {
        let frame = try MessageCodec.encode(HelloMessage(deviceID: "abc", deviceName: "iPhone", platform: "iOS"), type: .hello)
        let encoded = try FrameCodec.encode(frame)
        let parser = FrameParser()
        let first = try parser.append(encoded.prefix(5))
        XCTAssertTrue(first.isEmpty)
        let rest = try parser.append(encoded.suffix(from: 5))
        XCTAssertEqual(rest.count, 1)
        let hello = try MessageCodec.decode(HelloMessage.self, from: rest[0])
        XCTAssertEqual(hello.deviceName, "iPhone")
    }

    func testRejectsBadMagic() {
        let data = Data(repeating: 0, count: 12)
        XCTAssertThrowsError(try FrameCodec.decodeHeader(data))
    }

    func testRejectsOversizedPayload() {
        let payload = Data(repeating: 1, count: OpenPortalBonjour.maxPayloadSize + 1)
        XCTAssertThrowsError(try FrameCodec.encode(Frame(type: .fileChunk, payload: payload)))
    }

    func testSHA256MatchesKnownVector() {
        let digest = SHA256Hasher.hexDigest(of: Data("abc".utf8))
        XCTAssertEqual(digest, "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testChunkedFileHashMatchesInMemoryHash() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("hash-\(UUID().uuidString).bin")
        let payload = Data((0..<200_000).map { UInt8($0 % 251) })
        try payload.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let fileDigest = try SHA256Hasher.hexDigest(ofFile: url, chunkSize: 4096)
        XCTAssertEqual(fileDigest, SHA256Hasher.hexDigest(of: payload))
    }

    func testChunkedWriterVerifiesChecksum() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("writer-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }
        let payload = Data("open-portal-bytes".utf8)
        let writer = try ChunkedFileWriter(url: url, expectedSize: Int64(payload.count))
        try writer.append(payload)
        let digest = SHA256Hasher.hexDigest(of: payload)
        XCTAssertEqual(try writer.finish(expectedSHA256: digest), digest)
    }

    func testChunkedWriterRejectsMismatch() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("writer-bad-\(UUID().uuidString).bin")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try ChunkedFileWriter(url: url, expectedSize: 3)
        try writer.append(Data("abc".utf8))
        XCTAssertThrowsError(try writer.finish(expectedSHA256: "00")) { error in
            XCTAssertEqual(error as? OpenPortalError, .checksumMismatch)
        }
    }
}
