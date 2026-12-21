import CoreGraphics
import Foundation

/// A snapshot of everything the gesture engine needs for one frame.
public struct EngineConfiguration: Equatable, Sendable {
    public var leftEdge: EdgeAction = .brightness
    public var rightEdge: EdgeAction = .volume
    public var topEdge: EdgeAction = .seek
    public var bottomEdge: EdgeAction = .media
    public var leftEdgeEnabled: Bool = true
    public var rightEdgeEnabled: Bool = true
    public var topEdgeEnabled: Bool = true
    public var bottomEdgeEnabled: Bool = true
    public var edgeWidth: Double = 0.18
    public var bottomQuarterOnly: Bool = false
    public var sensitivity: Double = 1.0
    public var currentBrightness: Double = 0.5
    public var currentVolume: Double = 0.5
    public var mediaStripReverse: Bool = false
    public var topLeftCornerAction: CornerAction = .lockScreen
    public var topRightCornerAction: CornerAction = .mute
    public var bottomLeftCornerAction: CornerAction = .lowPowerMode
    public var bottomRightCornerAction: CornerAction = .showDesktop
    public var topLeftCornerEnabled: Bool = true
    public var topRightCornerEnabled: Bool = true
    public var bottomLeftCornerEnabled: Bool = true
    public var bottomRightCornerEnabled: Bool = true
    public var leftMiddleApp: EdgeMiddleApp = .alacritty
    public var rightMiddleApp: EdgeMiddleApp = .safari
    public var topMiddleApp: EdgeMiddleApp = .finder
    public var bottomMiddleApp: EdgeMiddleApp = .music
    public var leftMiddleEnabled: Bool = true
    public var rightMiddleEnabled: Bool = true
    public var topMiddleEnabled: Bool = true
    public var bottomMiddleEnabled: Bool = true
    public var tapToPlayEnabled: Bool = false
    public var fineControlWithModifiers: Bool = true
    public var preciseSliding: Bool = false
    public var tripleTapEnabled: Bool = true
    /// True while the frontmost app is in the user's pause list.
    public var paused: Bool = false

    public init() {}

    func action(for edge: Edge) -> EdgeAction {
        switch edge {
        case .left: return leftEdge
        case .right: return rightEdge
        case .top: return topEdge
        case .bottom: return bottomEdge
        }
    }

    func isEdgeEnabled(_ edge: Edge) -> Bool {
        switch edge {
        case .left: return leftEdgeEnabled
        case .right: return rightEdgeEnabled
        case .top: return topEdgeEnabled
        case .bottom: return bottomEdgeEnabled
        }
    }

    func action(for corner: Corner) -> CornerAction {
        switch corner {
        case .topLeft: return topLeftCornerAction
        case .topRight: return topRightCornerAction
        case .bottomLeft: return bottomLeftCornerAction
        case .bottomRight: return bottomRightCornerAction
        }
    }

    func isCornerEnabled(_ corner: Corner) -> Bool {
        switch corner {
        case .topLeft: return topLeftCornerEnabled
        case .topRight: return topRightCornerEnabled
        case .bottomLeft: return bottomLeftCornerEnabled
        case .bottomRight: return bottomRightCornerEnabled
        }
    }

    func enabledCornerAction(for corner: Corner) -> CornerAction? {
        isCornerEnabled(corner) ? action(for: corner) : nil
    }

    func middleApp(for edge: Edge) -> EdgeMiddleApp {
        switch edge {
        case .left: return leftMiddleApp
        case .right: return rightMiddleApp
        case .top: return topMiddleApp
        case .bottom: return bottomMiddleApp
        }
    }

    func isMiddleEnabled(_ edge: Edge) -> Bool {
        switch edge {
        case .left: return leftMiddleEnabled
        case .right: return rightMiddleEnabled
        case .top: return topMiddleEnabled
        case .bottom: return bottomMiddleEnabled
        }
    }

    /// The app a middle-edge double-tap launches, or nil when the edge or its
    /// middle double-tap switch is off.
    func enabledMiddleApp(for edge: Edge) -> EdgeMiddleApp? {
        guard isEdgeEnabled(edge), isMiddleEnabled(edge) else { return nil }
        return middleApp(for: edge)
    }
}

/// Things the engine can ask the app to do.
public enum MediaCommand: Sendable, Equatable {
    case playPause
    case next
    case previous
}

public protocol SlideEngineDelegate: AnyObject {
    func slideEngine(_ engine: SlideEngine, didBeginSlide target: EdgeAction)
    /// `fine` is true when the gesture is stepping by 1/64 (Precise Sliding
    /// or Shift + Option) rather than the normal 1/16.
    func slideEngine(_ engine: SlideEngine, didUpdateSlide target: EdgeAction, level: Double, fine: Bool)
    func slideEngine(_ engine: SlideEngine, didEndSlide target: EdgeAction, level: Double)
    /// Fired once every time the level crosses a haptic step.
    func slideEngine(_ engine: SlideEngine, didTick target: EdgeAction, level: Double)
    func slideEngine(_ engine: SlideEngine, didRecognize command: MediaCommand)
    /// A one-finger double-tap in a corner triggered its configured action.
    func slideEngine(_ engine: SlideEngine, didRecognizeCornerAction action: CornerAction)
    /// A double-tap in an edge's middle region launched its configured app.
    func slideEngine(_ engine: SlideEngine, didRecognizeMiddleApp app: EdgeMiddleApp)

    /// An edge assigned Seek: a slide started.
    func slideEngineDidBeginScrub(_ engine: SlideEngine)
    /// `offset` is how far the finger moved: 1.0 = across the edge's usable
    /// span, negative = backwards.
    func slideEngine(_ engine: SlideEngine, didUpdateScrub offset: Double)
    func slideEngine(_ engine: SlideEngine, didEndScrub offset: Double)
    /// A slide was abandoned (pause, disable, extra finger); do not treat it as completed.
    func slideEngine(_ engine: SlideEngine, didCancelSlide target: EdgeAction)
    /// A scrub was abandoned; no final seek should happen.
    func slideEngineDidCancelScrub(_ engine: SlideEngine)
}

/// Empty defaults, so a delegate only has to implement what it uses.
public extension SlideEngineDelegate {
    func slideEngine(_ engine: SlideEngine, didRecognizeMiddleApp app: EdgeMiddleApp) {}
    func slideEngineDidBeginScrub(_ engine: SlideEngine) {}
    func slideEngine(_ engine: SlideEngine, didUpdateScrub offset: Double) {}
    func slideEngine(_ engine: SlideEngine, didEndScrub offset: Double) {}
    func slideEngine(_ engine: SlideEngine, didCancelSlide target: EdgeAction) {}
    func slideEngineDidCancelScrub(_ engine: SlideEngine) {}
}

/// Turns raw contact frames into edge-slide gestures.
///
/// The engine is deliberately free of AppKit: it is fed `TouchFrame`s and
/// emits semantic events, which makes the messy part unit-testable.
public final class SlideEngine {
    public weak var delegate: SlideEngineDelegate?

    /// Live configuration (levels are read when a slide begins).
    public var configuration: () -> EngineConfiguration = { EngineConfiguration() }
    /// Live keyboard modifier state, used only for Shift + Option fine control.
    public var modifiers: () -> ModifierState = { .current }
    /// True during the short cooldown after a key press. Tap gestures are
    /// ignored then; edge slides still work. AppCoordinator injects the live
    /// system check, while tests default to no typing.
    public var isTyping: () -> Bool = { false }
    /// Optional debug log (used to check the three-finger tap on a real trackpad).
    public var log: ((String) -> Void)?

    private enum Kind {
        case level(target: EdgeAction, edge: Edge, startLevel: Double)
        case media(edge: Edge)
        case scrub(edge: Edge)
        case ignored
    }

    private struct CornerTapCandidate {
        let corner: Corner
        let id: Int32
        let startTime: TimeInterval
        let startX: Double
        let startY: Double
        var maxMove: Double
    }

    private struct MiddleTapCandidate {
        let edge: Edge
        let id: Int32
        let startTime: TimeInterval
        let startX: Double
        let startY: Double
        var maxMove: Double
        var rejected: Bool
    }

    private struct Gesture {
        var kind: Kind
        var startX: Double
        var startY: Double
        var startTime: TimeInterval
        var lastX: Double
        var lastY: Double
        var lastSeen: TimeInterval
        var moved: Bool
        var emittedLevel: Double
        var lastStep: Int
        var consumed: Bool
        var tapBlocked: Bool
        var lostFrames: Int
    }

    private var gesture: Gesture?
    /// The id of the finger sliding along the edge.
    private var slidingID: Int32?
    /// Where the holding finger started.
    private var holdStart: CGPoint?
    private var lastMediaTap: TimeInterval = -10

    // One-finger corner double-tap
    private var cornerTap: CornerTapCandidate?
    private var pendingCornerTap: (corner: Corner, time: TimeInterval)?

    // Edge-middle double-tap app launch
    private var middleTap: MiddleTapCandidate?
    private var pendingMiddleTap: (edge: Edge, time: TimeInterval)?

    // Three-finger tap
    private var tapStart: TimeInterval?
    private var tapMaxFingers = 0
    private var tapStartPoints: [Int32: CGPoint] = [:]
    private var tapSpoiled = false
    private var tapMaxMove = 0.0
    private var lastTapTime: TimeInterval = -10

    /// Contacts that were down while typing was recent. They stay ineligible
    /// for tap gestures until they lift, so a resting hand cannot turn into a
    /// tap when the cooldown ends. Edge slides ignore this set.
    private var typingOverlapContactIDs: Set<Int32> = []

    public init() {}

    /// True while a finger is being tracked (used to keep the cursor frozen).
    public var isTrackingSlide: Bool {
        guard let gesture else { return false }
        if case .level = gesture.kind { return gesture.moved }
        if case .scrub = gesture.kind { return gesture.moved }
        return false
    }

    // MARK: - Frame processing

    public func process(_ frame: TouchFrame) {
        let config = configuration()

        // While paused (the frontmost app is in the pause list), drop every
        // touch and abandon any gesture already in progress.
        guard !config.paused else {
            reset()
            return
        }

        let activeIDs = Set(frame.activeContacts.map(\.id))
        typingOverlapContactIDs.formIntersection(activeIDs)
        let typingRecently = isTyping()
        if typingRecently {
            typingOverlapContactIDs.formUnion(activeIDs)
        }
        let tapSuppressed = typingRecently || !typingOverlapContactIDs.isEmpty

        if tapSuppressed {
            suppressTapGestures()
        } else {
            // The three-finger tap works anywhere, so it is checked first.
            trackTaps(frame, config: config)

            // Corner double-taps are one-finger gestures, separate from edges.
            processCornerTap(frame, config: config)

            // Middle-edge double-taps work with one finger or one resting helper.
            processMiddleTap(frame, config: config)
        }

        // Every edge slide/swipe gesture uses two fingers, even during typing
        // cooldown; only the tap-based play/pause on a Media edge is blocked.
        processEdgeGesture(frame, config: config, tapSuppressed: tapSuppressed)
    }

    /// Drops any in-flight gesture (e.g. the app was disabled or paused).
    public func reset() {
        if let current = gesture { cancel(current) }
        gesture = nil
        slidingID = nil
        holdStart = nil
        typingOverlapContactIDs.removeAll()
        suppressTapGestures()
    }

    /// Clears every tap candidate and pending double-tap without touching an
    /// in-progress edge slide.
    private func suppressTapGestures() {
        cornerTap = nil
        pendingCornerTap = nil
        middleTap = nil
        pendingMiddleTap = nil
        tapStart = nil
        tapMaxFingers = 0
        tapStartPoints.removeAll()
        tapSpoiled = false
        tapMaxMove = 0
        lastMediaTap = -10
        lastTapTime = -10
    }

    // MARK: - Edge gestures

    /// Every edge gesture uses two fingers: one finger rests anywhere away
    /// from the edges (the "hold"), and another finger slides along an
    /// enabled edge.
    private func processEdgeGesture(
        _ frame: TouchFrame,
        config: EngineConfiguration,
        tapSuppressed: Bool
    ) {
        let active = frame.activeContacts

        // A slide is already going: keep following the same finger.
        if var current = gesture, let id = slidingID {
            if tapSuppressed { current.tapBlocked = true }
            if active.count > 2 {
                // Three or more fingers is a system gesture, so stop.
                cancel(current)
                gesture = nil
                slidingID = nil
                return
            }

            guard let finger = active.first(where: { $0.id == id }) else {
                // The sliding finger lifted, or the trackpad dropped a frame.
                current.lostFrames += 1
                if !current.moved || current.lostFrames > 5 || frame.timestamp - current.lastSeen > 0.12 {
                    finish(current, at: frame.timestamp, config: config)
                    gesture = nil
                    slidingID = nil
                } else {
                    gesture = current
                }
                return
            }

            // The holding finger has to stay still. If it moves, both fingers
            // are moving together: that is a normal two-finger swipe or
            // scroll, so stop and leave it to macOS. This is checked the
            // whole time, not only before the slide starts.
            if let start = holdStart,
               let hold = active.first(where: { $0.id != id }) {
                let holdMoved = hypot(hold.x - Double(start.x), hold.y - Double(start.y))
                let limit = current.moved ? 0.05 : 0.02
                if holdMoved > limit {
                    cancel(current)
                    current.kind = .ignored
                    current.moved = false
                }
            }

            current.lostFrames = 0
            current.lastX = finger.x
            current.lastY = finger.y
            current.lastSeen = frame.timestamp
            update(&current, point: CGPoint(x: finger.x, y: finger.y), now: frame.timestamp, config: config)
            gesture = current
            return
        }

        // Nothing tracked yet. We need exactly two fingers:
        // one on an enabled edge and one somewhere else (the hold).
        guard active.count == 2 else { return }

        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        var edgeFingers: [TouchContact] = []
        for contact in active {
            if let edge = geometry.edge(at: CGPoint(x: contact.x, y: contact.y)),
               config.isEdgeEnabled(edge) {
                edgeFingers.append(contact)
            }
        }

        // Both fingers on the edges, or neither of them, does not count.
        guard edgeFingers.count == 1, let edgeFinger = edgeFingers.first else {
            let spots = active.map { String(format: "(%.2f,%.2f)", $0.x, $0.y) }
            log?("2 fingers, no single edge finger: " + spots.joined(separator: " "))
            return
        }

        slidingID = edgeFinger.id
        if let hold = active.first(where: { $0.id != edgeFinger.id }) {
            holdStart = CGPoint(x: hold.x, y: hold.y)
        }
        begin(
            point: CGPoint(x: edgeFinger.x, y: edgeFinger.y),
            now: frame.timestamp,
            config: config,
            tapSuppressed: tapSuppressed
        )
    }

    // MARK: - Gesture lifecycle

    private func begin(
        point: CGPoint,
        now: TimeInterval,
        config: EngineConfiguration,
        tapSuppressed: Bool
    ) {
        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        let fine = isFine(config: config)

        guard let edge = geometry.edge(at: point) else {
            gesture = makeGesture(
                kind: .ignored,
                point: point,
                now: now,
                level: 0,
                fine: fine,
                config: config,
                tapBlocked: tapSuppressed
            )
            return
        }

        guard config.isEdgeEnabled(edge) else {
            gesture = makeGesture(
                kind: .ignored,
                point: point,
                now: now,
                level: 0,
                fine: fine,
                config: config,
                tapBlocked: tapSuppressed
            )
            return
        }

        let action = config.action(for: edge)
        switch action {
        case .volume, .brightness:
            let level = action == .volume ? config.currentVolume : config.currentBrightness
            gesture = makeGesture(
                kind: .level(target: action, edge: edge, startLevel: level),
                point: point,
                now: now,
                level: level,
                fine: fine,
                config: config,
                tapBlocked: tapSuppressed
            )
        case .seek:
            gesture = makeGesture(
                kind: .scrub(edge: edge),
                point: point,
                now: now,
                level: 0,
                fine: fine,
                config: config,
                tapBlocked: tapSuppressed
            )
        case .media:
            log?(String(format: "%@ media touch at (%.2f,%.2f)", edge.rawValue, point.x, point.y))
            gesture = makeGesture(
                kind: .media(edge: edge),
                point: point,
                now: now,
                level: 0,
                fine: fine,
                config: config,
                tapBlocked: tapSuppressed
            )
        }
    }

    private func update(_ gesture: inout Gesture, point: CGPoint, now: TimeInterval, config: EngineConfiguration) {
        let dx = point.x - gesture.startX
        let dy = point.y - gesture.startY

        switch gesture.kind {
        case let .level(target, edge, startLevel):
            let (primary, cross) = edge.primaryAndCross(dx: dx, dy: dy)
            if !gesture.moved {
                // Direction lock: a mostly cross-axis move is a swipe, not a
                // level slide, so drop it until the finger lifts.
                if abs(cross) > 0.015 && abs(cross) > abs(primary) {
                    gesture.kind = .ignored
                    return
                }
                // Only start once the finger has clearly moved along the
                // edge's axis: at least 2%, and mostly on-axis. Small wiggles
                // at the start of a perpendicular swipe do not count.
                guard abs(primary) > 0.02, abs(primary) > abs(cross) * 2 else { return }
            }
            guard abs(primary) > 0.006 else { return }
            if !gesture.moved {
                gesture.moved = true
                delegate?.slideEngine(self, didBeginSlide: target)
            }

            let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
            let span = geometry.travelSpan(for: edge)
            let raw = startLevel + (primary / span) * config.sensitivity
            let clamped = min(max(raw, 0), 1)

            let fine = isFine(config: config)
            let steps = fine ? 64.0 : 16.0
            let snapped = (clamped * steps).rounded() / steps

            if snapped != gesture.emittedLevel {
                gesture.emittedLevel = snapped
                delegate?.slideEngine(self, didUpdateSlide: target, level: snapped, fine: fine)
            }

            let step = Int((snapped * steps).rounded())
            if step != gesture.lastStep {
                gesture.lastStep = step
                delegate?.slideEngine(self, didTick: target, level: snapped)
            }

        case let .media(edge):
            let (primary, cross) = edge.primaryAndCross(dx: dx, dy: dy)
            // Direction lock: a Media edge only works along its own axis.
            // Only cancel when the finger clearly goes perpendicular first.
            // Small drift while the finger lands is normal.
            if !gesture.moved && abs(cross) > 0.04 && abs(cross) > abs(primary) * 2 {
                log?(String(format: "%@ media cancelled: perpendicular move (dx=%.3f dy=%.3f)", edge.rawValue, dx, dy))
                gesture.kind = .ignored
                return
            }
            if abs(primary) > 0.02 { gesture.moved = true }
            // About 6% of the trackpad span is enough for a skip at 1×
            // sensitivity; the global sensitivity scales that distance.
            let threshold = 0.06 / max(config.sensitivity, 0.1)
            guard abs(primary) > threshold, !gesture.consumed else { return }
            gesture.consumed = true
            log?(String(format: "%@ media swipe primary=%.3f", edge.rawValue, primary))
            // Defaults: left or up means next, right or down means previous.
            var forward = edge.isVertical ? primary > 0 : primary < 0
            if config.mediaStripReverse { forward.toggle() }
            delegate?.slideEngine(self, didRecognize: forward ? .next : .previous)

        case let .scrub(edge):
            let (primary, cross) = edge.primaryAndCross(dx: dx, dy: dy)
            if !gesture.moved {
                // A Seek edge only works along its own axis.
                if abs(cross) > 0.04 && abs(cross) > abs(primary) * 2 {
                    gesture.kind = .ignored
                    return
                }
                guard abs(primary) > 0.01, abs(primary) > abs(cross) else { return }
                gesture.moved = true
                delegate?.slideEngineDidBeginScrub(self)
            }
            let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
            let span = geometry.travelSpan(for: edge)
            let offset = primary / span * config.sensitivity
            delegate?.slideEngine(self, didUpdateScrub: offset)

        case .ignored:
            break
        }
    }

    private func finish(_ gesture: Gesture, at now: TimeInterval, config: EngineConfiguration) {
        let duration = now - gesture.startTime
        let travel = hypot(gesture.lastX - gesture.startX, gesture.lastY - gesture.startY)
        let isTap = !gesture.moved && duration < 0.4 && travel < 0.03

        switch gesture.kind {
        case let .level(target, _, _):
            if gesture.moved {
                delegate?.slideEngine(self, didEndSlide: target, level: gesture.emittedLevel)
            }

        case let .media(edge):
            // An enabled middle-edge app owns double-taps in its middle region;
            // Media play/pause remains when that app switch is off.
            let start = CGPoint(x: gesture.startX, y: gesture.startY)
            let middleAppOwnsTap = middleAppTakesPrecedence(at: start, on: edge, config: config)
            if isTap, config.tapToPlayEnabled, !middleAppOwnsTap, !gesture.tapBlocked {
                if now - lastMediaTap < 0.45 {
                    lastMediaTap = -10
                    delegate?.slideEngine(self, didRecognize: .playPause)
                } else {
                    lastMediaTap = now
                }
            }

        case let .scrub(edge):
            if gesture.moved {
                let dx = gesture.lastX - gesture.startX
                let dy = gesture.lastY - gesture.startY
                let (primary, _) = edge.primaryAndCross(dx: dx, dy: dy)
                let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
                let span = geometry.travelSpan(for: edge)
                let offset = primary / span * config.sensitivity
                delegate?.slideEngine(self, didEndScrub: offset)
            }

        case .ignored:
            break
        }
    }

    private func cancel(_ gesture: Gesture) {
        if case .scrub = gesture.kind, gesture.moved {
            delegate?.slideEngineDidCancelScrub(self)
        }
        if case let .level(target, _, _) = gesture.kind, gesture.moved {
            delegate?.slideEngine(self, didCancelSlide: target)
        }
    }

    // MARK: - Corner double-taps

    /// One-finger double-tap in a corner runs that corner's configured action.
    /// Corner taps never feed the two-finger edge path, and any extra finger
    /// cancels the candidate so multi-finger gestures stay untouched.
    private func processCornerTap(_ frame: TouchFrame, config: EngineConfiguration) {
        let active = frame.activeContacts

        if active.isEmpty {
            guard let candidate = cornerTap else { return }
            cornerTap = nil
            let duration = frame.timestamp - candidate.startTime
            guard duration < 0.4,
                  candidate.maxMove < 0.03,
                  let action = config.enabledCornerAction(for: candidate.corner) else {
                pendingCornerTap = nil
                return
            }
            if let pending = pendingCornerTap,
               pending.corner == candidate.corner,
               frame.timestamp >= pending.time,
               frame.timestamp - pending.time < 0.45 {
                pendingCornerTap = nil
                delegate?.slideEngine(self, didRecognizeCornerAction: action)
            } else {
                pendingCornerTap = (candidate.corner, frame.timestamp)
            }
            return
        }

        // A corner tap is strictly one finger. A second finger turns the touch
        // into a two-finger edge gesture or a multi-finger system gesture.
        guard active.count == 1, let contact = active.first else {
            cornerTap = nil
            pendingCornerTap = nil
            return
        }

        if var candidate = cornerTap {
            guard contact.id == candidate.id else {
                cornerTap = nil
                pendingCornerTap = nil
                return
            }
            let moved = hypot(Double(contact.x) - candidate.startX, Double(contact.y) - candidate.startY)
            candidate.maxMove = max(candidate.maxMove, moved)
            if candidate.maxMove > 0.03 {
                cornerTap = nil
                pendingCornerTap = nil
                return
            }
            cornerTap = candidate
            return
        }

        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        let point = CGPoint(x: contact.x, y: contact.y)
        guard let corner = geometry.corner(at: point),
              config.isCornerEnabled(corner) else {
            pendingCornerTap = nil
            return
        }
        cornerTap = CornerTapCandidate(
            corner: corner,
            id: contact.id,
            startTime: frame.timestamp,
            startX: Double(contact.x),
            startY: Double(contact.y),
            maxMove: 0
        )
    }

    // MARK: - Edge-middle double-taps

    /// Double-tapping the middle of any edge launches that edge's configured
    /// app. It works with one finger or with a second resting finger, but a
    /// third finger cancels the candidate so three-finger taps stay separate.
    private func processMiddleTap(_ frame: TouchFrame, config: EngineConfiguration) {
        let active = frame.activeContacts

        if var candidate = middleTap {
            if active.count > 2 {
                middleTap = nil
                pendingMiddleTap = nil
                return
            }
            guard let contact = active.first(where: { $0.id == candidate.id }) else {
                middleTap = nil
                finishMiddleTap(candidate, at: frame.timestamp, config: config)
                return
            }
            let moved = hypot(Double(contact.x) - candidate.startX, Double(contact.y) - candidate.startY)
            candidate.maxMove = max(candidate.maxMove, moved)
            if candidate.maxMove > 0.03 {
                candidate.rejected = true
                pendingMiddleTap = nil
            }
            middleTap = candidate
            return
        }

        guard active.count <= 2 else {
            pendingMiddleTap = nil
            return
        }
        guard !active.isEmpty else { return }

        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        var matches: [(contact: TouchContact, edge: Edge)] = []
        for contact in active {
            let point = CGPoint(x: contact.x, y: contact.y)
            guard let edge = geometry.middleEdge(at: point),
                  config.enabledMiddleApp(for: edge) != nil else {
                continue
            }
            matches.append((contact, edge))
        }

        // Two contacts in middle regions are ambiguous; require one edge finger
        // and at most one resting second finger, matching the edge-slide rule.
        // Any touch outside a middle region also breaks a pending double-tap.
        guard matches.count == 1, let match = matches.first else {
            pendingMiddleTap = nil
            return
        }
        middleTap = MiddleTapCandidate(
            edge: match.edge,
            id: match.contact.id,
            startTime: frame.timestamp,
            startX: Double(match.contact.x),
            startY: Double(match.contact.y),
            maxMove: 0,
            rejected: false
        )
    }

    private func finishMiddleTap(
        _ candidate: MiddleTapCandidate,
        at now: TimeInterval,
        config: EngineConfiguration
    ) {
        let duration = now - candidate.startTime
        guard !candidate.rejected,
              duration < 0.4,
              candidate.maxMove < 0.03,
              let app = config.enabledMiddleApp(for: candidate.edge) else {
            pendingMiddleTap = nil
            return
        }
        if let pending = pendingMiddleTap,
           pending.edge == candidate.edge,
           now >= pending.time,
           now - pending.time < 0.45 {
            pendingMiddleTap = nil
            delegate?.slideEngine(self, didRecognizeMiddleApp: app)
        } else {
            pendingMiddleTap = (candidate.edge, now)
        }
    }

    /// True when the point sits in an edge's middle region whose app launch is
    /// enabled, so the legacy Media double-tap must not also fire.
    private func middleAppTakesPrecedence(
        at point: CGPoint,
        on edge: Edge,
        config: EngineConfiguration
    ) -> Bool {
        guard config.enabledMiddleApp(for: edge) != nil else { return false }
        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        return geometry.middleEdge(at: point) == edge
    }

    // MARK: - Three-finger tap

    /// One quick tap with three fingers at once, anywhere on the trackpad,
    /// is play/pause.
    private func trackTaps(_ frame: TouchFrame, config: EngineConfiguration) {
        guard config.tripleTapEnabled else {
            tapStart = nil
            return
        }
        let active = frame.activeContacts

        // All fingers lifted: was that a three-finger tap?
        if active.isEmpty {
            guard let start = tapStart else { return }
            tapStart = nil

            let duration = frame.timestamp - start
            let quick = duration < 0.5
            let notTooSoon = frame.timestamp - lastTapTime > 0.5
            if tapMaxFingers >= 3 {
                log?(String(format: "touch ended: fingers=%d duration=%.3fs maxMove=%.3f spoiled=%@ -> %@",
                            tapMaxFingers, duration, tapMaxMove, tapSpoiled ? "yes" : "no",
                            (quick && notTooSoon && !tapSpoiled && tapMaxFingers == 3) ? "PLAY/PAUSE" : "ignored"))
            }
            if quick, notTooSoon, !tapSpoiled, tapMaxFingers == 3 {
                lastTapTime = frame.timestamp
                delegate?.slideEngine(self, didRecognize: .playPause)
            }
            return
        }

        // First finger down: start a new touch.
        if tapStart == nil {
            tapStart = frame.timestamp
            tapMaxFingers = 0
            tapStartPoints = [:]
            tapSpoiled = false
            tapMaxMove = 0
        }

        tapMaxFingers = max(tapMaxFingers, active.count)
        // Four or more fingers is a system gesture, not our tap.
        if active.count > 3 { tapSpoiled = true }

        for contact in active {
            let point = CGPoint(x: contact.x, y: contact.y)
            if let first = tapStartPoints[contact.id] {
                // A finger that slides means a swipe, not a tap.
                let moved = Double(hypot(point.x - first.x, point.y - first.y))
                tapMaxMove = max(tapMaxMove, moved)
                if moved > 0.06 {
                    tapSpoiled = true
                }
            } else {
                tapStartPoints[contact.id] = point
            }
        }
    }

    // MARK: - Helpers

    private func makeGesture(
        kind: Kind,
        point: CGPoint,
        now: TimeInterval,
        level: Double,
        fine: Bool,
        config: EngineConfiguration,
        tapBlocked: Bool
    ) -> Gesture {
        let steps = fine ? 64.0 : 16.0
        return Gesture(
            kind: kind,
            startX: point.x,
            startY: point.y,
            startTime: now,
            lastX: point.x,
            lastY: point.y,
            lastSeen: now,
            moved: false,
            emittedLevel: (level * steps).rounded() / steps,
            lastStep: Int((level * steps).rounded()),
            consumed: false,
            tapBlocked: tapBlocked,
            lostFrames: 0
        )
    }

    private func isFine(config: EngineConfiguration) -> Bool {
        if config.preciseSliding { return true }
        guard config.fineControlWithModifiers else { return false }
        let state = modifiers()
        return state.contains(.shift) && state.contains(.option)
    }
}

private extension Edge {
    /// Side edges slide and swipe vertically; top and bottom edges run
    /// horizontally.
    var isVertical: Bool {
        self == .left || self == .right
    }

    func primaryAndCross(dx: Double, dy: Double) -> (primary: Double, cross: Double) {
        isVertical ? (dy, dx) : (dx, dy)
    }
}
