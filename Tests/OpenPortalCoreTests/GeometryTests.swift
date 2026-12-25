import CoreGraphics
import XCTest
@testable import OpenPortalCore

final class GeometryTests: XCTestCase {
    func testRightEdgeStackSitsOnTrailingEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let layout = PortalLayout(edge: .right, screenFrame: screen, visibleFrame: screen.insetBy(dx: 0, dy: 24))
        let panel = layout.stackPanelFrame
        XCTAssertEqual(panel.maxX, screen.maxX, accuracy: 0.01)
        XCTAssertEqual(panel.minX, screen.maxX - panel.width, accuracy: 0.01)
        let slot = layout.screenSlotFrame(index: 0)
        XCTAssertGreaterThan(slot.minX, screen.midX)
        XCTAssertLessThanOrEqual(slot.maxX, screen.maxX)
    }

    func testLeftEdgeStackSitsOnLeadingEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let layout = PortalLayout(edge: .left, screenFrame: screen, visibleFrame: screen)
        let panel = layout.stackPanelFrame
        XCTAssertEqual(panel.minX, screen.minX, accuracy: 0.01)
        let slot = layout.screenSlotFrame(index: 0)
        XCTAssertLessThan(slot.maxX, screen.midX)
    }

    func testSlotsStackDownwardWithoutOverlap() {
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let layout = PortalLayout(edge: .right, screenFrame: screen, visibleFrame: screen)
        let first = layout.slotFrame(index: 0, panelFrame: layout.stackPanelFrame)
        let second = layout.slotFrame(index: 1, panelFrame: layout.stackPanelFrame)
        XCTAssertGreaterThan(first.minY, second.maxY)
        XCTAssertEqual(first.minX, second.minX, accuracy: 0.01)
    }

    func testEmergenceOriginIsOutsideActiveEdge() {
        let screen = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let right = PortalLayout(edge: .right, screenFrame: screen, visibleFrame: screen)
        let left = PortalLayout(edge: .left, screenFrame: screen, visibleFrame: screen)
        XCTAssertGreaterThan(right.emergenceOrigin().x, screen.maxX)
        XCTAssertLessThan(left.emergenceOrigin().x, screen.minX)
    }

    func testNotchIslandCentersOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let frame = NotchGeometry.islandFrame(screenFrame: screen, safeAreaTop: 37, expanded: false)
        XCTAssertEqual(frame.midX, screen.midX, accuracy: 0.5)
        XCTAssertTrue(NotchGeometry.hasNotch(safeAreaTop: 37))
        XCTAssertFalse(NotchGeometry.hasNotch(safeAreaTop: 0))
        let pill = NotchGeometry.islandFrame(screenFrame: screen, safeAreaTop: 0, expanded: false)
        XCTAssertLessThanOrEqual(pill.maxY, screen.maxY - 20)
    }
}
