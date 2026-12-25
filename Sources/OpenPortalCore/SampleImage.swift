import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum SampleImage {
    public static func writeDemoJPEG(to url: URL, width: Int = 1200, height: Int = 900) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw OpenPortalError.ioFailure("Could not create demo image context.")
        }

        let colors = [
            CGColor(red: 0.18, green: 0.42, blue: 0.95, alpha: 1),
            CGColor(red: 0.55, green: 0.22, blue: 0.86, alpha: 1),
            CGColor(red: 0.95, green: 0.38, blue: 0.28, alpha: 1),
            CGColor(red: 0.98, green: 0.76, blue: 0.22, alpha: 1)
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0, 0.35, 0.7, 1]) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: 0, y: 0),
                end: CGPoint(x: width, y: height),
                options: []
            )
        }

        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
        context.fillEllipse(in: CGRect(x: width / 5, y: height / 4, width: width / 2, height: height / 2))
        context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
        context.setLineWidth(10)
        context.strokeEllipse(in: CGRect(x: width / 3, y: height / 3, width: width / 4, height: height / 4))

        guard let image = context.makeImage() else {
            throw OpenPortalError.ioFailure("Could not rasterize demo image.")
        }
        let folder = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw OpenPortalError.ioFailure("Could not create demo JPEG.")
        }
        let properties: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: 0.86]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw OpenPortalError.ioFailure("Could not write demo JPEG.")
        }
    }
}
