import XCTest
@testable import OpenPortalCore

final class StackStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortalStack-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testFIFOCapDropsOldestItemsAndDeletesFiles() throws {
        let store = StackStore(directory: directory, cap: 2)
        let first = try ingestDemo(named: "one.jpg", into: store)
        _ = try ingestDemo(named: "two.jpg", into: store)
        _ = try ingestDemo(named: "three.jpg", into: store)
        XCTAssertEqual(store.items.count, 2)
        XCTAssertEqual(store.items.map(\.fileName), ["three.jpg", "two.jpg"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.fileURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.thumbnailURL.path))
    }

    func testClearRemovesItemsAndFiles() throws {
        let store = StackStore(directory: directory, cap: 20)
        let item = try ingestDemo(named: "keep.jpg", into: store)
        store.clear()
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: item.fileURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: item.thumbnailURL.path))
    }

    func testRemoveDeletesSingleItem() throws {
        let store = StackStore(directory: directory, cap: 20)
        let item = try ingestDemo(named: "solo.jpg", into: store)
        store.remove(id: item.id)
        XCTAssertTrue(store.items.isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: item.fileURL.path))
    }

    func testReloadRestoresPersistedIndex() throws {
        let store = StackStore(directory: directory, cap: 20)
        _ = try ingestDemo(named: "persist.jpg", into: store)
        let reloaded = StackStore(directory: directory, cap: 20)
        XCTAssertEqual(reloaded.items.count, 1)
        XCTAssertEqual(reloaded.items.first?.fileName, "persist.jpg")
    }

    private func ingestDemo(named name: String, into store: StackStore) throws -> StackItem {
        let url = directory.appendingPathComponent(name)
        try SampleImage.writeDemoJPEG(to: url, width: 640, height: 480)
        return try store.ingest(fileAt: url, fileName: name, mimeType: "image/jpeg")
    }
}
