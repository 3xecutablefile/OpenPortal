import AppKit
import Foundation

let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("OpenPortal.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func drawIcon(size: Int) -> NSImage {
    let image = NSImage(size: NSSize(width: size, height: size))
    image.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let radius = CGFloat(size) * 0.22
    let path = NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: radius, yRadius: radius)
    NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.14, alpha: 1).setFill()
    path.fill()

    let portal = NSBezierPath(roundedRect: NSRect(x: CGFloat(size) * 0.62, y: CGFloat(size) * 0.18, width: CGFloat(size) * 0.16, height: CGFloat(size) * 0.64), xRadius: CGFloat(size) * 0.08, yRadius: CGFloat(size) * 0.08)
    NSColor(calibratedRed: 0.45, green: 0.72, blue: 1.0, alpha: 1).setFill()
    portal.fill()

    let photo = NSBezierPath(roundedRect: NSRect(x: CGFloat(size) * 0.18, y: CGFloat(size) * 0.32, width: CGFloat(size) * 0.38, height: CGFloat(size) * 0.36), xRadius: CGFloat(size) * 0.05, yRadius: CGFloat(size) * 0.05)
    NSColor.white.setFill()
    photo.fill()
    image.unlockFocus()
    return image
}

for (name, size) in sizes {
    let image = drawIcon(size: size)
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else {
        fputs("Failed to render \(name)\n", stderr)
        exit(1)
    }
    try png.write(to: iconset.appendingPathComponent(name))
}

let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output]
try process.run()
process.waitUntilExit()
if process.terminationStatus != 0 {
    exit(process.terminationStatus)
}
try? FileManager.default.removeItem(at: iconset)
