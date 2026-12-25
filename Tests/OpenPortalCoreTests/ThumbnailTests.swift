import CoreGraphics
import ImageIO
import XCTest
@testable import OpenPortalCore

final class ThumbnailTests: XCTestCase {
    func testDownsamplesLargeImageToMax256() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortalThumb-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let source = directory.appendingPathComponent("large.jpg")
        try SampleImage.writeDemoJPEG(to: source, width: 2400, height: 1800)
        let thumb = directory.appendingPathComponent("thumb.png")
        let size = try ThumbnailDownsampler.writeThumbnail(from: source, to: thumb)
        XCTAssertLessThanOrEqual(max(size.width, size.height), 256)
        XCTAssertTrue(FileManager.default.fileExists(atPath: thumb.path))

        guard let imageSource = CGImageSourceCreateWithURL(thumb as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return XCTFail("Thumbnail was not a readable image")
        }
        XCTAssertLessThanOrEqual(max(image.width, image.height), 256)
    }

    func testDocumentThumbnailForNonImage() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("OpenPortalDoc-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("notes.txt")
        try "hello".write(to: source, atomically: true, encoding: .utf8)
        let thumb = directory.appendingPathComponent("notes.thumb.png")
        let size = try ThumbnailDownsampler.writeThumbnail(from: source, to: thumb)
        XCTAssertEqual(size.width, 256)
        XCTAssertTrue(FileManager.default.fileExists(atPath: thumb.path))
    }
}
