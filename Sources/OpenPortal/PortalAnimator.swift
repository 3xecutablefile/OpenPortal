import AppKit
import OpenPortalCore
import QuartzCore

@MainActor
final class PortalAnimator {
    private var panel: NSPanel?
    private var completion: (() -> Void)?

    func play(effect: PortalEffect, edge: PortalEdge, thumbnailURL: URL, completion: @escaping () -> Void) {
        tearDown()
        self.completion = completion
        guard let screen = NSScreen.main else {
            completion()
            return
        }
        let layout = PortalLayout(edge: edge, screenFrame: screen.frame, visibleFrame: screen.visibleFrame)
        let frame = layout.portalPanelFrame
        let panel = NSPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isReleasedWhenClosed = false

        let view = PortalEffectView(frame: CGRect(origin: .zero, size: frame.size), effect: effect, edge: edge, thumbnailURL: thumbnailURL)
        panel.contentView = view
        panel.orderFrontRegardless()
        self.panel = panel

        view.start { [weak self] in
            self?.tearDown()
            completion()
        }
    }

    func tearDown() {
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        completion = nil
    }
}

final class PortalEffectView: NSView {
    private let effect: PortalEffect
    private let edge: PortalEdge
    private let thumbnailURL: URL
    private var finished = false

    init(frame: CGRect, effect: PortalEffect, edge: PortalEdge, thumbnailURL: URL) {
        self.effect = effect
        self.edge = edge
        self.thumbnailURL = thumbnailURL
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func start(completion: @escaping () -> Void) {
        switch effect {
        case .rainbow: playRainbow()
        case .space: playSpace()
        case .retro: playRetro()
        case .volcano: playVolcano()
        }
        flyThumbnail()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) { [weak self] in
            guard let self, !self.finished else { return }
            self.finished = true
            completion()
        }
    }

    private func edgeX(width: CGFloat) -> CGFloat {
        edge == .left ? 0 : bounds.width - width
    }

    private func playRainbow() {
        let gradient = CAGradientLayer()
        gradient.frame = CGRect(x: edgeX(width: 18), y: bounds.midY - 180, width: 18, height: 360)
        gradient.colors = [
            NSColor.systemRed.cgColor,
            NSColor.systemOrange.cgColor,
            NSColor.systemYellow.cgColor,
            NSColor.systemGreen.cgColor,
            NSColor.systemBlue.cgColor,
            NSColor.systemPurple.cgColor,
            NSColor.systemRed.cgColor
        ]
        gradient.startPoint = CGPoint(x: 0.5, y: 0)
        gradient.endPoint = CGPoint(x: 0.5, y: 1)
        gradient.cornerRadius = 9
        layer?.addSublayer(gradient)

        let glow = CAGradientLayer()
        glow.frame = gradient.frame.insetBy(dx: -16, dy: -20)
        glow.colors = gradient.colors
        glow.opacity = 0.45
        glow.startPoint = gradient.startPoint
        glow.endPoint = gradient.endPoint
        layer?.insertSublayer(glow, below: gradient)

        let slide = CABasicAnimation(keyPath: "position.y")
        slide.fromValue = bounds.midY - 80
        slide.toValue = bounds.midY + 80
        slide.duration = 1.1
        slide.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        gradient.add(slide, forKey: "slide")
        glow.add(slide, forKey: "slide")

        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0
        fade.toValue = 1
        fade.duration = 0.2
        fade.autoreverses = true
        fade.beginTime = CACurrentMediaTime() + 0.9
        gradient.add(fade, forKey: "fade")
    }

    private func playSpace() {
        let vortex = CAGradientLayer()
        vortex.type = .radial
        vortex.frame = CGRect(x: edgeX(width: 180), y: bounds.midY - 90, width: 180, height: 180)
        vortex.colors = [
            NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.85, alpha: 0.95).cgColor,
            NSColor(calibratedRed: 0.45, green: 0.18, blue: 0.85, alpha: 0.9).cgColor,
            NSColor(calibratedRed: 0.98, green: 0.55, blue: 0.18, alpha: 0.7).cgColor,
            NSColor.clear.cgColor
        ]
        vortex.startPoint = CGPoint(x: 0.5, y: 0.5)
        vortex.endPoint = CGPoint(x: 1, y: 1)
        layer?.addSublayer(vortex)

        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = CGFloat.pi * 2
        spin.duration = 1.2
        vortex.add(spin, forKey: "spin")

        let rocket = makeRocketLayer()
        let startX = edge == .left ? 8 : bounds.width - 56
        rocket.position = CGPoint(x: startX, y: bounds.midY - 28)
        layer?.addSublayer(rocket)
        let fly = CABasicAnimation(keyPath: "position.x")
        fly.fromValue = startX
        fly.toValue = edge == .left ? bounds.width - 20 : 20
        fly.duration = 1.05
        fly.timingFunction = CAMediaTimingFunction(name: .easeOut)
        rocket.add(fly, forKey: "fly")
    }

    private func playRetro() {
        let pixel: CGFloat = 8
        let cols = 4
        let rows = 28
        let originX = edge == .left ? 0 : bounds.width - CGFloat(cols) * pixel
        let originY = bounds.midY - CGFloat(rows) * pixel / 2
        for row in 0..<rows {
            for col in 0..<cols {
                let block = CALayer()
                block.frame = CGRect(
                    x: originX + CGFloat(col) * pixel,
                    y: originY + CGFloat(row) * pixel,
                    width: pixel - 1,
                    height: pixel - 1
                )
                let on = (row + col) % 2 == 0
                block.backgroundColor = on
                    ? NSColor(calibratedRed: 0.25, green: 0.95, blue: 0.35, alpha: 1).cgColor
                    : NSColor(calibratedRed: 0.05, green: 0.35, blue: 0.12, alpha: 1).cgColor
                block.magnificationFilter = .nearest
                layer?.addSublayer(block)
                let blink = CABasicAnimation(keyPath: "opacity")
                blink.fromValue = 0.15
                blink.toValue = 1
                blink.duration = 0.12
                blink.beginTime = CACurrentMediaTime() + Double(row) * 0.02
                blink.autoreverses = true
                blink.repeatCount = 4
                block.add(blink, forKey: "blink")
            }
        }
    }

    private func playVolcano() {
        let magma = CAGradientLayer()
        magma.frame = CGRect(x: edgeX(width: 22), y: bounds.midY - 200, width: 22, height: 400)
        magma.colors = [
            NSColor(calibratedRed: 0.35, green: 0.05, blue: 0.02, alpha: 1).cgColor,
            NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.05, alpha: 1).cgColor,
            NSColor(calibratedRed: 1.0, green: 0.75, blue: 0.15, alpha: 1).cgColor,
            NSColor(calibratedRed: 0.85, green: 0.12, blue: 0.04, alpha: 1).cgColor
        ]
        magma.cornerRadius = 8
        layer?.addSublayer(magma)

        let emitter = CAEmitterLayer()
        emitter.emitterPosition = CGPoint(x: magma.frame.midX, y: magma.frame.minY + 20)
        emitter.emitterShape = .line
        emitter.emitterSize = CGSize(width: 8, height: 1)
        emitter.emitterMode = .outline
        let cell = CAEmitterCell()
        cell.birthRate = 40
        cell.lifetime = 1.1
        cell.velocity = 80
        cell.velocityRange = 30
        cell.emissionLongitude = .pi / 2
        cell.emissionRange = 0.4
        cell.scale = 0.08
        cell.scaleRange = 0.04
        cell.alphaSpeed = -0.7
        cell.color = NSColor.orange.cgColor
        cell.contents = emberImage()
        emitter.emitterCells = [cell]
        layer?.addSublayer(emitter)

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            emitter.birthRate = 0
        }
    }

    private func flyThumbnail() {
        guard let image = NSImage(contentsOf: thumbnailURL),
              let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let thumb = CALayer()
        thumb.contents = cgImage
        thumb.contentsGravity = .resizeAspectFill
        thumb.masksToBounds = true
        thumb.cornerRadius = 12
        thumb.frame = CGRect(x: edge == .left ? -70 : bounds.width - 10, y: bounds.midY - 40, width: 80, height: 80)
        layer?.addSublayer(thumb)
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = thumb.position.x
        move.toValue = edge == .left ? 70 : bounds.width - 70
        move.duration = 0.7
        move.timingFunction = CAMediaTimingFunction(name: .easeOut)
        move.fillMode = .forwards
        move.isRemovedOnCompletion = false
        thumb.add(move, forKey: "emerge")
    }

    private func makeRocketLayer() -> CALayer {
        let layer = CALayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 48, height: 20)
        let body = CAShapeLayer()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 4, y: 10))
        path.addLine(to: CGPoint(x: 30, y: 16))
        path.addLine(to: CGPoint(x: 44, y: 10))
        path.addLine(to: CGPoint(x: 30, y: 4))
        path.closeSubpath()
        body.path = path
        body.fillColor = NSColor.white.cgColor
        layer.addSublayer(body)

        let window = CAShapeLayer()
        window.path = CGPath(ellipseIn: CGRect(x: 24, y: 7, width: 6, height: 6), transform: nil)
        window.fillColor = NSColor.systemTeal.cgColor
        layer.addSublayer(window)

        let flame = CAShapeLayer()
        let flamePath = CGMutablePath()
        flamePath.move(to: CGPoint(x: 4, y: 10))
        flamePath.addLine(to: CGPoint(x: 0, y: 13))
        flamePath.addLine(to: CGPoint(x: 0, y: 7))
        flamePath.closeSubpath()
        flame.path = flamePath
        flame.fillColor = NSColor.systemOrange.cgColor
        layer.addSublayer(flame)
        if edge == .right {
            layer.transform = CATransform3DMakeScale(-1, 1, 1)
        }
        return layer
    }

    private func emberImage() -> CGImage? {
        let size = 16
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(NSColor.orange.cgColor)
        context.fillEllipse(in: CGRect(x: 2, y: 2, width: 12, height: 12))
        return context.makeImage()
    }
}
