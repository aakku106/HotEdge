import CoreGraphics
import Foundation

/// A snapshot of everything the gesture engine needs for one frame.
public struct EngineConfiguration: Equatable, Sendable {
    public var leftEdge: EdgeAction = .brightness
    public var rightEdge: EdgeAction = .volume
    public var leftEdgeEnabled: Bool = true
    public var rightEdgeEnabled: Bool = true
    public var edgeWidth: Double = 0.18
    public var bottomQuarterOnly: Bool = false
    public var sensitivity: Double = 1.0
    public var currentBrightness: Double = 0.5
    public var currentVolume: Double = 0.5
    public var mediaStripEnabled: Bool = true
    public var mediaStripReverse: Bool = false
    public var mediaStripSensitivity: Double = 1.0
    public var quickMuteEnabled: Bool = true
    public var tapToPlayEnabled: Bool = false
    public var requireModifier: ModifierRequirement = .none
    public var fineControlWithModifiers: Bool = true
    public var preciseSliding: Bool = false
    public var topScrubEnabled: Bool = true
    public var topScrubSensitivity: Double = 1.0
    public var tripleTapEnabled: Bool = true
    public var mediaStripOneFinger: Bool = false
    /// True while the frontmost app is in the user's pause list.
    public var paused: Bool = false

    public init() {}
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

    /// Top edge: a sideways slide started.
    func slideEngineDidBeginScrub(_ engine: SlideEngine)
    /// `offset` is how far the finger moved: 1.0 = across the usable width, negative = backwards.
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
        case slider(target: EdgeAction, edge: Edge, startLevel: Double)
        case media
        case scrub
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

    /// How much of the trackpad width counts as one full scrub (offset 1.0).
    private static let scrubSpan = 0.75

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
        if case .slider = gesture.kind { return gesture.moved }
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

    /// One finger rests anywhere away from the side edges (the "hold"),
    /// and another finger slides up or down on the left or right edge.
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
        // a holding finger. Only the bottom 8%, so normal pointer moves
        // lower on the trackpad do not skip tracks by accident.
        if active.count == 1, config.mediaStripOneFinger, config.mediaStripEnabled,
           let finger = active.first,
           finger.y <= 0.08, finger.x > config.edgeWidth, finger.x < 1 - config.edgeWidth {
            slidingID = finger.id
            holdStart = nil
            begin(point: CGPoint(x: finger.x, y: finger.y), now: frame.timestamp, config: config)
            return
        }

        // Nothing tracked yet. We need exactly two fingers:
        // one on a side edge (the slider) and one somewhere else (the hold).
        guard active.count == 2 else { return }

        let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
        var sideFingers: [TouchContact] = []
        for contact in active {
            let edge = geometry.edge(at: CGPoint(x: contact.x, y: contact.y))
            let isLeft = edge == .left && config.leftEdgeEnabled
            let isRight = edge == .right && config.rightEdgeEnabled
            let isTop = edge == .top && config.topScrubEnabled
            let isBottom = edge == .bottom && config.mediaStripEnabled
            if isLeft || isRight || isTop || isBottom {
                sideFingers.append(contact)
            }
        }

        // Both fingers on the edges, or neither of them, does not count.
        guard sideFingers.count == 1, let slider = sideFingers.first else {
            let spots = active.map { String(format: "(%.2f,%.2f)", $0.x, $0.y) }
            log?("2 fingers, no single edge finger: " + spots.joined(separator: " "))
            return
        }

        slidingID = slider.id
        if let hold = active.first(where: { $0.id != slider.id }) {
            holdStart = CGPoint(x: hold.x, y: hold.y)
        }
        begin(point: CGPoint(x: slider.x, y: slider.y), now: frame.timestamp, config: config)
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

        switch edge {
        case .top:
            guard config.topScrubEnabled else {
                gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: fine, config: config)
                return
            }
            gesture = makeGesture(kind: .scrub, point: point, now: now, level: 0, fine: fine, config: config)
        case .bottom:
            guard config.mediaStripEnabled else {
                gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: fine, config: config)
                return
            }
            log?(String(format: "bottom strip touch at (%.2f,%.2f)", point.x, point.y))
            gesture = makeGesture(kind: .media, point: point, now: now, level: 0, fine: fine, config: config)
        case .left, .right:
            guard edge == .left ? config.leftEdgeEnabled : config.rightEdgeEnabled else {
                gesture = makeGesture(kind: .ignored, point: point, now: now, level: 0, fine: fine, config: config)
                return
            }
            let target = edge == .left ? config.leftEdge : config.rightEdge
            let level = target == .volume ? config.currentVolume : config.currentBrightness
            gesture = makeGesture(
                kind: .slider(target: target, edge: edge, startLevel: level),
                point: point,
                now: now,
                level: level,
                fine: fine,
                config: config
            )
        }
    }

    private func update(_ gesture: inout Gesture, point: CGPoint, now: TimeInterval, config: EngineConfiguration) {
        let dx = point.x - gesture.startX
        let dy = point.y - gesture.startY

        // Touching down inside the Quick Mute corner and then sliding is a
        // volume/brightness slide, not a failed tap.
        if case .corner = gesture.kind, abs(dy) > 0.012, abs(dy) > abs(dx) {
            guard config.rightEdgeEnabled else {
                gesture.kind = .ignored
                return
            }
            let target = config.rightEdge
            let level = target == .volume ? config.currentVolume : config.currentBrightness
            let steps = isFine(config: config) ? 64.0 : 16.0
            gesture.kind = .slider(target: target, edge: .right, startLevel: level)
            gesture.emittedLevel = (level * steps).rounded() / steps
            gesture.lastStep = Int((level * steps).rounded())
            update(&gesture, point: point, now: now, config: config)
            return
        }

        switch gesture.kind {
        case let .slider(target, edge, startLevel):
            if !gesture.moved {
                // Direction lock: a mostly sideways move is a swipe, not a
                // slide, so drop it until the finger lifts.
                if abs(dx) > 0.015 && abs(dx) > abs(dy) {
                    gesture.kind = .ignored
                    return
                }
                // Only start once the finger has clearly moved up or down:
                // at least 2% of the trackpad, and mostly vertical. Small
                // wiggles at the start of a sideways swipe do not count.
                guard abs(dy) > 0.02, abs(dy) > abs(dx) * 2 else { return }
            }
            guard abs(dy) > 0.006 else { return }
            if !gesture.moved {
                gesture.moved = true
                delegate?.slideEngine(self, didBeginSlide: target)
            }

            let geometry = EdgeGeometry(edgeWidth: config.edgeWidth, bottomQuarterOnly: config.bottomQuarterOnly)
            let span = geometry.travelSpan(for: edge)
            let raw = startLevel + (dy / span) * config.sensitivity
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

        case .media:
            guard config.mediaStripEnabled else { return }
            // Direction lock: the bottom edge only works sideways.
            // Only cancel when the finger clearly goes up or down first.
            // Small drift while the finger lands is normal.
            if !gesture.moved && abs(dy) > 0.04 && abs(dy) > abs(dx) * 2 {
                log?(String(format: "bottom strip cancelled: moved up/down (dx=%.3f dy=%.3f)", dx, dy))
                gesture.kind = .ignored
                return
            }
            if abs(dx) > 0.02 { gesture.moved = true }
            // About 6% of the trackpad width is enough for a skip.
            let threshold = 0.06 / max(config.mediaStripSensitivity, 0.1)
            guard abs(dx) > threshold, !gesture.consumed else { return }
            gesture.consumed = true
            log?(String(format: "bottom strip swipe dx=%.3f", dx))
            // Swiping left means "forward" on the media strip.
            var forward = dx < 0
            if config.mediaStripReverse { forward.toggle() }
            delegate?.slideEngine(self, didRecognize: forward ? .next : .previous)

        case .scrub:
            if !gesture.moved {
                // The opposite direction lock: the top edge only works sideways.
                if abs(dy) > 0.04 && abs(dy) > abs(dx) * 2 {
                    gesture.kind = .ignored
                    return
                }
                guard abs(dx) > 0.01, abs(dx) > abs(dy) else { return }
                gesture.moved = true
                delegate?.slideEngineDidBeginScrub(self)
            }
            let offset = dx / Self.scrubSpan * config.topScrubSensitivity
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
        case let .slider(target, _, _):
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

        case .scrub:
            if gesture.moved {
                let offset = (gesture.lastX - gesture.startX) / Self.scrubSpan * config.topScrubSensitivity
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
        if case let .slider(target, _, _) = gesture.kind, gesture.moved {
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
