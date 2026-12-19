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
    public var quickMuteEnabled: Bool = true
    public var tapToPlayEnabled: Bool = false
    public var requireModifier: ModifierRequirement = .none
    public var fineControlWithModifiers: Bool = true
    public var preciseSliding: Bool = false
    public var tripleTapEnabled: Bool = true
    public var mediaStripOneFinger: Bool = false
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
}

/// Things the engine can ask the app to do.
public enum MediaCommand: Sendable, Equatable {
    case playPause
    case next
    case previous
    case mute
}

public protocol SlideEngineDelegate: AnyObject {
    func slideEngine(_ engine: SlideEngine, didBeginSlide target: EdgeAction)
    func slideEngine(_ engine: SlideEngine, didUpdateSlide target: EdgeAction, level: Double)
    func slideEngine(_ engine: SlideEngine, didEndSlide target: EdgeAction, level: Double)
    /// Fired once every time the level crosses a haptic step.
    func slideEngine(_ engine: SlideEngine, didTick target: EdgeAction, level: Double)
    func slideEngine(_ engine: SlideEngine, didRecognize command: MediaCommand)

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
    /// Live modifier state, used for the "require modifier" and fine-control options.
    public var modifiers: () -> ModifierState = { .current }
    /// Optional debug log (used to check the three-finger tap on a real trackpad).
    public var log: ((String) -> Void)?

    private enum Kind {
        case level(target: EdgeAction, edge: Edge, startLevel: Double)
        case media(edge: Edge)
        case scrub(edge: Edge)
        case corner
        case ignored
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
        var lostFrames: Int
    }

    private var gesture: Gesture?
    /// In "Second Finger" mode, the id of the finger that is sliding.
    private var slidingID: Int32?
    /// In "Second Finger" mode, where the holding finger started.
    private var holdStart: CGPoint?
    private var lastCornerTap: TimeInterval = -10
    private var lastMediaTap: TimeInterval = -10

    // Three-finger tap
    private var tapStart: TimeInterval?
    private var tapMaxFingers = 0
    private var tapStartPoints: [Int32: CGPoint] = [:]
    private var tapSpoiled = false
    private var tapMaxMove = 0.0
    private var lastTapTime: TimeInterval = -10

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

        // The three-finger tap works in every mode, so it is checked first.
        trackTaps(frame, config: config)

        // "Second Finger" mode has its own rules for how many fingers are down.
        if config.requireModifier == .secondFinger {
            processTwoFinger(frame, config: config)
            return
        }

        let active = frame.activeContacts

        if var current = gesture {
            if active.isEmpty {
                current.lostFrames += 1
                // A tap ends the moment the finger lifts; a slide survives a
                // few dropped frames so it does not stop halfway (1.8 fix).
                if !current.moved || current.lostFrames > 5 || frame.timestamp - current.lastSeen > 0.12 {
                    finish(current, at: frame.timestamp, config: config)
                    gesture = nil
                }
                return
            }

            guard active.count == 1, let point = active.first else {
                // Extra fingers mean the user wants a system gesture.
                cancel(current)
                gesture = nil
                return
            }

            current.lostFrames = 0
            current.lastX = point.x
            current.lastY = point.y
            current.lastSeen = frame.timestamp
            update(&current, point: CGPoint(x: point.x, y: point.y), now: frame.timestamp, config: config)
            gesture = current
            return
        }

        guard active.count == 1, let point = active.first else { return }
        begin(point: CGPoint(x: point.x, y: point.y), now: frame.timestamp, config: config)
    }

    /// Drops any in-flight gesture (e.g. the app was disabled or paused).
    public func reset() {
        if let current = gesture { cancel(current) }
        gesture = nil
        slidingID = nil
        holdStart = nil
        tapStart = nil
        tapMaxFingers = 0
        tapStartPoints.removeAll()
        tapSpoiled = false
        tapMaxMove = 0
    }

    // MARK: - Second finger mode

    /// One finger rests anywhere away from the edges (the "hold"), and
    /// another finger slides along an enabled edge.
    private func processTwoFinger(_ frame: TouchFrame, config: EngineConfiguration) {
        let active = frame.activeContacts

        // A slide is already going: keep following the same finger.
        if var current = gesture, let id = slidingID {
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

        // Optional: one finger on the very bottom edge works too, without
        // a holding finger. Only the bottom 8% and only when the bottom edge
        // is enabled and assigned Media, so normal pointer moves do not skip
        // tracks by accident.
        if active.count == 1,
           config.mediaStripOneFinger,
           config.bottomEdgeEnabled,
           config.bottomEdge == .media,
           let finger = active.first,
           finger.y <= 0.08, finger.x > config.edgeWidth, finger.x < 1 - config.edgeWidth {
            slidingID = finger.id
            holdStart = nil
            begin(point: CGPoint(x: finger.x, y: finger.y), now: frame.timestamp, config: config)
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
        begin(point: CGPoint(x: edgeFinger.x, y: edgeFinger.y), now: frame.timestamp, config: config)
    }

    // MARK: - Gesture lifecycle

    private func begin(point: CGPoint, now: TimeInterval, config: EngineConfiguration) {
        guard ModifierState.modifierRequirementSatisfied(config.requireModifier, by: modifiers()) else {
            gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: false, config: config)
            return
        }

        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        let fine = isFine(config: config)

        if config.quickMuteEnabled, geometry.isQuickMuteCorner(point) {
            gesture = makeGesture(kind: .corner, point: point, now: now, level: 0, fine: fine, config: config)
            return
        }

        guard let edge = geometry.edge(at: point) else {
            gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: fine, config: config)
            return
        }

        guard config.isEdgeEnabled(edge) else {
            gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: fine, config: config)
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
                config: config
            )
        case .seek:
            gesture = makeGesture(kind: .scrub(edge: edge), point: point, now: now, level: 0, fine: fine, config: config)
        case .media:
            log?(String(format: "%@ media touch at (%.2f,%.2f)", edge.rawValue, point.x, point.y))
            gesture = makeGesture(kind: .media(edge: edge), point: point, now: now, level: 0, fine: fine, config: config)
        }
    }

    private func update(_ gesture: inout Gesture, point: CGPoint, now: TimeInterval, config: EngineConfiguration) {
        let dx = point.x - gesture.startX
        let dy = point.y - gesture.startY

        // Touching down inside the Quick Mute corner and then sliding down is
        // the right edge's gesture, not a failed tap.
        if case .corner = gesture.kind, abs(dy) > 0.012, abs(dy) > abs(dx) {
            guard config.rightEdgeEnabled else {
                gesture.kind = .ignored
                return
            }
            switch config.rightEdge {
            case .volume, .brightness:
                let target = config.rightEdge
                let level = target == .volume ? config.currentVolume : config.currentBrightness
                let steps = isFine(config: config) ? 64.0 : 16.0
                gesture.kind = .level(target: target, edge: .right, startLevel: level)
                gesture.emittedLevel = (level * steps).rounded() / steps
                gesture.lastStep = Int((level * steps).rounded())
            case .seek:
                gesture.kind = .scrub(edge: .right)
            case .media:
                gesture.kind = .media(edge: .right)
            }
            update(&gesture, point: point, now: now, config: config)
            return
        }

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

            let steps = isFine(config: config) ? 64.0 : 16.0
            let snapped = (clamped * steps).rounded() / steps

            if snapped != gesture.emittedLevel {
                gesture.emittedLevel = snapped
                delegate?.slideEngine(self, didUpdateSlide: target, level: snapped)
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

        case .corner, .ignored:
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

        case .media:
            if isTap, config.tapToPlayEnabled {
                if now - lastMediaTap < 0.45 {
                    lastMediaTap = -10
                    delegate?.slideEngine(self, didRecognize: .playPause)
                } else {
                    lastMediaTap = now
                }
            }

        case .corner:
            if isTap {
                if now - lastCornerTap < 0.45 {
                    lastCornerTap = -10
                    delegate?.slideEngine(self, didRecognize: .mute)
                } else {
                    lastCornerTap = now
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
        config: EngineConfiguration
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

private extension ModifierState {
    /// Whether the user is holding whatever the setting asks for.
    static func modifierRequirementSatisfied(_ requirement: ModifierRequirement, by available: ModifierState) -> Bool {
        switch requirement {
        case .none: return true
        case .fn: return available.contains(.fn)
        case .option: return available.contains(.option)
        case .control: return available.contains(.control)
        // Checked with the finger positions in processTwoFinger instead.
        case .secondFinger: return true
        }
    }
}
