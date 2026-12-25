import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ThumbnailDownsampler {
    public static let maxPixelSize = 256

    public static func isImage(url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }

    @discardableResult
    public static func writeThumbnail(
        from sourceURL: URL,
        to destinationURL: URL,
        maxPixelSize: Int = maxPixelSize
    ) throws -> CGSize {
        if isImage(url: sourceURL) {
            return try writeImageThumbnail(from: sourceURL, to: destinationURL, maxPixelSize: maxPixelSize)
        }
        return try writeDocumentThumbnail(named: sourceURL.lastPathComponent, to: destinationURL, maxPixelSize: maxPixelSize)
    }

    public static func writeImageThumbnail(
        from sourceURL: URL,
        to destinationURL: URL,
        maxPixelSize: Int = maxPixelSize
    ) throws -> CGSize {
        guard let source = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
            throw OpenPortalError.ioFailure("Could not read image at \(sourceURL.lastPathComponent).")
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw OpenPortalError.ioFailure("Could not downsample \(sourceURL.lastPathComponent).")
        }
        try writePNG(image, to: destinationURL)
        return CGSize(width: image.width, height: image.height)
    }

    public static func writeDocumentThumbnail(
        named fileName: String,
        to destinationURL: URL,
        maxPixelSize: Int = maxPixelSize
    ) throws -> CGSize {
        let side = max(64, min(maxPixelSize, 256))
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw OpenPortalError.ioFailure("Could not create document thumbnail.")
        }
        context.setFillColor(CGColor(red: 0.16, green: 0.18, blue: 0.22, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(CGColor(red: 0.92, green: 0.93, blue: 0.95, alpha: 1))
        let inset = CGFloat(side) * 0.22
        context.fill(CGRect(x: inset, y: inset * 0.7, width: CGFloat(side) - inset * 2, height: CGFloat(side) - inset * 1.4))
        context.setFillColor(CGColor(red: 0.35, green: 0.55, blue: 0.95, alpha: 1))
        context.fill(CGRect(x: inset, y: CGFloat(side) - inset * 1.5, width: CGFloat(side) - inset * 2, height: inset * 0.55))
        guard let image = context.makeImage() else {
            throw OpenPortalError.ioFailure("Could not rasterize document thumbnail.")
        }
        try writePNG(image, to: destinationURL)
        _ = fileName
        return CGSize(width: side, height: side)
    }

    public static func writePNG(_ image: CGImage, to url: URL) throws {
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw OpenPortalError.ioFailure("Could not create thumbnail destination.")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw OpenPortalError.ioFailure("Could not write thumbnail.")
        }
    }
}
