import AppKit

final class RoundedCornersOverlay {
    private var panels: [NSPanel] = []

    func show() {
        tearDown()
        for screen in NSScreen.screens {
            let panel = NSPanel(
                contentRect: screen.frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.ignoresMouseEvents = true
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            panel.isReleasedWhenClosed = false
            panel.contentView = CornersView(frame: CGRect(origin: .zero, size: screen.frame.size))
            panel.orderFrontRegardless()
            panels.append(panel)
        }
    }

    func tearDown() {
        panels.forEach {
            $0.orderOut(nil)
            $0.contentView = nil
        }
        panels.removeAll()
    }
}

final class CornersView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = 12
        NSColor.black.setFill()
        let path = NSBezierPath(rect: bounds)
        let inner = NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius)
        path.append(inner.reversed)
        path.fill()
    }
}
