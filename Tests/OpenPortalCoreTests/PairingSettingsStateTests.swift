import XCTest
@testable import OpenPortalCore

final class PairingSettingsStateTests: XCTestCase {
    func testPINFormatAndMatch() {
        let pin = PairingPIN.generate()
        XCTAssertTrue(PairingPIN.isValidFormat(pin))
        XCTAssertTrue(PairingPIN.matches(pin, expected: pin))
        XCTAssertFalse(PairingPIN.matches("12", expected: pin))
        XCTAssertFalse(PairingPIN.matches("0000", expected: "0001"))
    }

    func testPairingStoreTrustAndRevoke() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("pair-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = PairingStore(fileURL: url)
        let record = try store.trust(id: "phone-1", name: "iPhone", platform: "iOS", token: "token-1")
        XCTAssertTrue(store.isTrusted(deviceID: "phone-1", token: "token-1"))
        XCTAssertEqual(record.name, "iPhone")
        let reloaded = PairingStore(fileURL: url)
        XCTAssertEqual(reloaded.all().count, 1)
        try reloaded.revoke(id: "phone-1")
        XCTAssertTrue(reloaded.all().isEmpty)
    }

    func testSettingsRoundTripAndClamp() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("settings-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let store = SettingsStore(fileURL: url)
        try store.update { settings in
            settings.portalEdge = .left
            settings.portalEffect = .volcano
            settings.stackCap = 99
            settings.islandEnabled = false
            settings.nowPlayingEnabled = false
        }
        XCTAssertEqual(store.settings.stackCap, 40)
        let reloaded = SettingsStore(fileURL: url)
        XCTAssertEqual(reloaded.settings.portalEdge, .left)
        XCTAssertEqual(reloaded.settings.portalEffect, .volcano)
        XCTAssertFalse(reloaded.settings.islandEnabled)
        XCTAssertFalse(reloaded.settings.nowPlayingEnabled)
    }

    func testTransferStateMachineHappyPath() {
        var machine = TransferStateMachine()
        machine.startDiscovery()
        XCTAssertEqual(machine.progress.phase, .discovering)
        machine.connect(fileName: "a.jpg", totalBytes: 100)
        machine.beginPairing()
        machine.beginTransfer(fileName: "a.jpg", totalBytes: 100)
        machine.advance(bytes: 40)
        XCTAssertEqual(machine.progress.bytesTransferred, 40)
        machine.advance(bytes: 80)
        XCTAssertEqual(machine.progress.bytesTransferred, 100)
        machine.beginVerification()
        machine.complete()
        XCTAssertTrue(machine.isTerminal)
        XCTAssertEqual(machine.progress.phase, .completed)
    }

    func testTransferStateMachineFailure() {
        var machine = TransferStateMachine()
        machine.beginTransfer(fileName: "b.jpg", totalBytes: 10)
        machine.fail("boom")
        XCTAssertEqual(machine.progress.phase, .failed)
        XCTAssertEqual(machine.progress.errorMessage, "boom")
        machine.reset()
        XCTAssertEqual(machine.progress.phase, .idle)
    }

    func testMemoryFootprintIsPositive() {
        XCTAssertGreaterThan(MemoryFootprint.residentBytes(), 0)
    }
}
