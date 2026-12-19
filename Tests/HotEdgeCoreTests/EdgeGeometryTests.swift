import CoreGraphics
import XCTest
@testable import HotEdgeCore

final class EdgeGeometryTests: XCTestCase {
    func testDetectsEachEdge() {
        let geometry = EdgeGeometry(edgeWidth: 0.2)
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.05, y: 0.5)), .left)
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.95, y: 0.5)), .right)
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.5, y: 0.05)), .bottom)
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.5, y: 0.95)), .top)
        XCTAssertNil(geometry.edge(at: CGPoint(x: 0.5, y: 0.5)))
    }

    func testTravelSpanUsesHorizontalSpanForTopAndBottomEdges() {
        let geometry = EdgeGeometry(edgeWidth: 0.18)
        XCTAssertEqual(geometry.travelSpan(for: .top), 0.75, accuracy: 0.0001)
        XCTAssertEqual(geometry.travelSpan(for: .bottom), 0.75, accuracy: 0.0001)
        XCTAssertEqual(geometry.travelSpan(for: .left), 0.75, accuracy: 0.0001)
        XCTAssertEqual(geometry.travelSpan(for: .right), 0.75, accuracy: 0.0001)

        let quarter = EdgeGeometry(edgeWidth: 0.18, bottomQuarterOnly: true)
        XCTAssertEqual(quarter.travelSpan(for: .left), 0.75 * 0.25, accuracy: 0.0001)
        XCTAssertEqual(quarter.travelSpan(for: .bottom), 0.75, accuracy: 0.0001)
    }

    func testCornerPicksNearestEdge() {
        let geometry = EdgeGeometry(edgeWidth: 0.2)
        // Bottom-left corner: closer to the bottom (y = 0.02) than the left (x = 0.15).
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.15, y: 0.02)), .bottom)
        // Bottom-right corner: closer to the right.
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.99, y: 0.02)), .right)
    }

    func testBottomQuarterOnlyLimitsSideEdges() {
        let geometry = EdgeGeometry(edgeWidth: 0.2, bottomQuarterOnly: true)
        XCTAssertEqual(geometry.edge(at: CGPoint(x: 0.05, y: 0.1)), .left)
        XCTAssertNil(geometry.edge(at: CGPoint(x: 0.05, y: 0.7)))
    }

    func testDetectsEachCorner() {
        let geometry = EdgeGeometry(cornerSize: 0.16)
        XCTAssertEqual(geometry.corner(at: CGPoint(x: 0.05, y: 0.95)), .topLeft)
        XCTAssertEqual(geometry.corner(at: CGPoint(x: 0.95, y: 0.95)), .topRight)
        XCTAssertEqual(geometry.corner(at: CGPoint(x: 0.05, y: 0.05)), .bottomLeft)
        XCTAssertEqual(geometry.corner(at: CGPoint(x: 0.95, y: 0.05)), .bottomRight)
        XCTAssertNil(geometry.corner(at: CGPoint(x: 0.5, y: 0.5)))
        XCTAssertNil(geometry.corner(at: CGPoint(x: 0.05, y: 0.5)))
        XCTAssertNil(geometry.corner(at: CGPoint(x: 0.5, y: 0.95)))
        XCTAssertNil(geometry.corner(at: CGPoint(x: 0.95, y: 0.5)))
        XCTAssertNil(geometry.corner(at: CGPoint(x: -0.1, y: 0.95)))
        XCTAssertNil(geometry.corner(at: CGPoint(x: 0.95, y: 1.1)))
    }

    func testCornerSizeIsClamped() {
        XCTAssertEqual(EdgeGeometry(cornerSize: 0.01).cornerSize, 0.05, accuracy: 0.0001)
        XCTAssertEqual(EdgeGeometry(cornerSize: 0.9).cornerSize, 0.4, accuracy: 0.0001)
    }

    func testOutOfRangePointsAreIgnored() {
        let geometry = EdgeGeometry()
        XCTAssertNil(geometry.edge(at: CGPoint(x: -0.2, y: 0.5)))
        XCTAssertNil(geometry.edge(at: CGPoint(x: 0.5, y: 1.4)))
    }

    func testMiddleEdgeDetectsOffCenterPointsAndExcludesCorners() {
        let geometry = EdgeGeometry(edgeWidth: 0.2)
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.05, y: 0.5)), .left)
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.95, y: 0.5)), .right)
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.3, y: 0.95)), .top)
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.7, y: 0.05)), .bottom)

        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: 0.05, y: 0.95)))
        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: 0.95, y: 0.95)))
        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: 0.05, y: 0.05)))
        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: 0.95, y: 0.05)))
        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: 0.5, y: 0.5)))
        XCTAssertNil(geometry.middleEdge(at: CGPoint(x: -0.2, y: 0.5)))
    }

    func testMiddleEdgeIgnoresBottomQuarterOnly() {
        let geometry = EdgeGeometry(edgeWidth: 0.2, bottomQuarterOnly: true)
        XCTAssertNil(geometry.edge(at: CGPoint(x: 0.05, y: 0.7)))
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.05, y: 0.7)), .left)
        XCTAssertEqual(geometry.middleEdge(at: CGPoint(x: 0.95, y: 0.7)), .right)
    }

    func testEdgeMiddleTitles() {
        XCTAssertEqual(Edge.left.middleTitle, "Left Middle")
        XCTAssertEqual(Edge.right.middleTitle, "Right Middle")
        XCTAssertEqual(Edge.top.middleTitle, "Top Middle")
        XCTAssertEqual(Edge.bottom.middleTitle, "Bottom Middle")
    }
}
