import CoreGraphics
import Foundation

public struct PortalLayout: Equatable, Sendable {
    public var edge: PortalEdge
    public var screenFrame: CGRect
    public var visibleFrame: CGRect
    public var thumbnailSize: CGSize
    public var spacing: CGFloat
    public var edgeInset: CGFloat
    public var topInset: CGFloat
    public var portalThickness: CGFloat

    public init(
        edge: PortalEdge,
        screenFrame: CGRect,
        visibleFrame: CGRect,
        thumbnailSize: CGSize = CGSize(width: 92, height: 92),
        spacing: CGFloat = 10,
        edgeInset: CGFloat = 12,
        topInset: CGFloat = 16,
        portalThickness: CGFloat = 28
    ) {
        self.edge = edge
        self.screenFrame = screenFrame
        self.visibleFrame = visibleFrame
        self.thumbnailSize = thumbnailSize
        self.spacing = spacing
        self.edgeInset = edgeInset
        self.topInset = topInset
        self.portalThickness = portalThickness
    }

    public var stackPanelFrame: CGRect {
        let width = thumbnailSize.width + edgeInset * 2
        let x: CGFloat
        switch edge {
        case .left:
            x = screenFrame.minX
        case .right:
            x = screenFrame.maxX - width
        }
        return CGRect(x: x, y: screenFrame.minY, width: width, height: screenFrame.height)
    }

    public var portalPanelFrame: CGRect {
        let width = max(portalThickness * 8, 220)
        let x: CGFloat
        switch edge {
        case .left:
            x = screenFrame.minX
        case .right:
            x = screenFrame.maxX - width
        }
        return CGRect(x: x, y: screenFrame.minY, width: width, height: screenFrame.height)
    }

    public func slotFrame(index: Int, panelFrame: CGRect) -> CGRect {
        let localX = edgeInset
        let stride = thumbnailSize.height + spacing
        let top = panelFrame.height - topInset - thumbnailSize.height
        let y = top - CGFloat(index) * stride
        return CGRect(x: localX, y: y, width: thumbnailSize.width, height: thumbnailSize.height)
    }

    public func screenSlotFrame(index: Int) -> CGRect {
        let panel = stackPanelFrame
        let local = slotFrame(index: index, panelFrame: panel)
        return CGRect(
            x: panel.minX + local.minX,
            y: panel.minY + local.minY,
            width: local.width,
            height: local.height
        )
    }

    public func emergenceOrigin() -> CGPoint {
        let y = visibleFrame.midY
        switch edge {
        case .left:
            return CGPoint(x: screenFrame.minX - thumbnailSize.width * 0.35, y: y)
        case .right:
            return CGPoint(x: screenFrame.maxX + thumbnailSize.width * 0.35, y: y)
        }
    }

    public func maxVisibleSlots() -> Int {
        let usable = max(0, visibleFrame.height - topInset * 2)
        let stride = thumbnailSize.height + spacing
        guard stride > 0 else { return 0 }
        return max(1, Int(floor((usable + spacing) / stride)))
    }
}

public enum NotchGeometry {
    public static func islandFrame(
        screenFrame: CGRect,
        safeAreaTop: CGFloat,
        expanded: Bool,
        compactSize: CGSize = CGSize(width: 168, height: 32),
        expandedSize: CGSize = CGSize(width: 340, height: 78)
    ) -> CGRect {
        let size = expanded ? expandedSize : compactSize
        let x = screenFrame.midX - size.width / 2
        let y: CGFloat
        if safeAreaTop > 0 {
            y = screenFrame.maxY - safeAreaTop - (expanded ? 8 : 2)
        } else {
            y = screenFrame.maxY - size.height - 28
        }
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    public static func hasNotch(safeAreaTop: CGFloat) -> Bool {
        safeAreaTop >= 24
    }
}
