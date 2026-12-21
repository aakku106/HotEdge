import CoreGraphics

/// The four usable edges of the trackpad, in normalised coordinates where
/// `x` goes left → right and `y` goes bottom → top (see `TrackpadMonitor`).
public enum Edge: String, Codable, CaseIterable, Sendable {
    case left
    case right
    case bottom
    case top

    public var label: String {
        switch self {
        case .left: return "Left edge"
        case .right: return "Right edge"
        case .bottom: return "Bottom edge"
        case .top: return "Top edge"
        }
    }

    /// Human-readable name for the edge's middle double-tap region.
    public var middleTitle: String {
        switch self {
        case .left: return "Left Middle"
        case .right: return "Right Middle"
        case .bottom: return "Bottom Middle"
        case .top: return "Top Middle"
        }
    }
}

/// Pure geometry helpers. All input points are normalised to 0…1.
public struct EdgeGeometry: Sendable {
    /// Width of the edge band as a fraction of the trackpad dimension.
    public var edgeWidth: Double
    /// Restrict the left/right edges to the lower quarter of the trackpad.
    public var bottomQuarterOnly: Bool
    /// Size of each corner square as a fraction of the trackpad dimensions.
    public var cornerSize: Double

    public init(edgeWidth: Double = 0.18, bottomQuarterOnly: Bool = false, cornerSize: Double = 0.16) {
        self.edgeWidth = min(max(edgeWidth, 0.05), 0.45)
        self.bottomQuarterOnly = bottomQuarterOnly
        self.cornerSize = min(max(cornerSize, 0.05), 0.4)
    }

    public init(settings: Settings) {
        self.init(edgeWidth: settings.edgeWidth, bottomQuarterOnly: settings.bottomQuarterOnly)
    }

    /// Which edge, if any, the point is close enough to.
    ///
    /// When a point sits in a corner the closest edge wins, so the bottom
    /// strip never steals touches that are clearly on the left or right band.
    public func edge(at point: CGPoint) -> Edge? {
        let x = Double(point.x)
        let y = Double(point.y)
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }

        // Top and bottom strips are at least 15% tall, even when the side
        // edges are set very thin, so they stay easy to hit.
        let stripWidth = max(edgeWidth, 0.15)

        var candidates: [(edge: Edge, distance: Double)] = []
        if x <= edgeWidth { candidates.append((.left, x)) }
        if x >= 1 - edgeWidth { candidates.append((.right, 1 - x)) }
        if y <= stripWidth { candidates.append((.bottom, y)) }
        // The top edge is only the middle part, so the top of the left and
        // right edges still belongs to the volume/brightness sliders.
        if y >= 1 - stripWidth, x > edgeWidth, x < 1 - edgeWidth {
            candidates.append((.top, 1 - y))
        }

        guard let best = candidates.min(by: { $0.distance < $1.distance }) else { return nil }

        if bottomQuarterOnly, best.edge == .left || best.edge == .right, y > 0.25 {
            return nil
        }
        return best.edge
    }

    /// The corner region containing the point, if any.
    public func corner(at point: CGPoint) -> Corner? {
        let x = Double(point.x)
        let y = Double(point.y)
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }

        let nearBottom = y <= cornerSize
        let nearTop = y >= 1 - cornerSize
        if x <= cornerSize {
            if nearTop { return .topLeft }
            if nearBottom { return .bottomLeft }
        } else if x >= 1 - cornerSize {
            if nearTop { return .topRight }
            if nearBottom { return .bottomRight }
        }
        return nil
    }

    /// The middle region of an edge containing the point, excluding corners.
    /// Unlike `edge(at:)`, this ignores `bottomQuarterOnly` because that option
    /// only shortens side-edge sliding spans; the whole middle of each edge is
    /// available for a double-tap app launch.
    public func middleEdge(at point: CGPoint) -> Edge? {
        guard corner(at: point) == nil else { return nil }
        let slidingGeometry = EdgeGeometry(
            edgeWidth: edgeWidth,
            bottomQuarterOnly: false,
            cornerSize: cornerSize
        )
        return slidingGeometry.edge(at: point)
    }

    /// The span of primary-axis trackpad travel that maps onto a full gesture:
    /// vertical on the side edges, horizontal on the top and bottom edges.
    public func travelSpan(for edge: Edge) -> Double {
        switch edge {
        case .top, .bottom:
            return 0.75
        case .left, .right:
            let usable = bottomQuarterOnly ? 0.25 : 1.0
            return 0.75 * usable
        }
    }
}
