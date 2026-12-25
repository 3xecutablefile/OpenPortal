import XCTest
@testable import OpenPortalCore

final class LoopbackTransferTests: XCTestCase {
    func testPairedLoopbackFileTransfer() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortalLoop-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let pairing = PairingStore(fileURL: root.appendingPathComponent("paired.json"))
        let incoming = root.appendingPathComponent("incoming", isDirectory: true)
        try FileManager.default.createDirectory(at: incoming, withIntermediateDirectories: true)

        let server = PortalServer(
            pairingStore: pairing,
            incomingDirectory: incoming,
            deviceName: "TestMac",
            advertiseBonjour: false
        )
        let received = expectation(description: "file received")
        var incomingTransfer: IncomingTransfer?
        server.onTransfer = { transfer in
            incomingTransfer = transfer
            received.fulfill()
        }
        server.onPairingPrompt = { prompt in
            server.approve(connectionID: prompt.connectionID)
        }
        try server.start()
        defer { server.stop() }

        try await waitUntil(timeout: 3) { server.port != 0 }

        let source = root.appendingPathComponent("payload.jpg")
        try SampleImage.writeDemoJPEG(to: source, width: 800, height: 600)
        let expectedHash = try SHA256Hasher.hexDigest(ofFile: source)

        let client = PortalClient(
            hello: HelloMessage(deviceID: "ios-test", deviceName: "TestPhone", platform: "iOS")
        )
        try await client.connect(host: "127.0.0.1", port: server.port)
        try await client.waitForRemoteApproval()
        try await client.sendFile(at: source)
        await fulfillment(of: [received], timeout: 5)

        XCTAssertEqual(incomingTransfer?.sha256, expectedHash)
        XCTAssertEqual(incomingTransfer?.fileName, "payload.jpg")
        client.disconnect()
    }

    private func waitUntil(timeout: TimeInterval, predicate: @escaping () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if predicate() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("Timed out waiting for condition")
    }
}
