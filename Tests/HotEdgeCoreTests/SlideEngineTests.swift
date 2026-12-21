import CoreGraphics
import XCTest
@testable import HotEdgeCore

private final class Recorder: SlideEngineDelegate {
    var begins: [EdgeAction] = []
    var updates: [(EdgeAction, Double)] = []
    var updateFine: [Bool] = []
    var ends: [(EdgeAction, Double)] = []
    var cancelledSlides: [EdgeAction] = []
    var ticks: [(EdgeAction, Double)] = []
    var commands: [MediaCommand] = []
    var cornerActions: [CornerAction] = []
    var middleApps: [EdgeMiddleApp] = []
    var scrubBegins = 0
    var scrubUpdates: [Double] = []
    var scrubEnds: [Double] = []
    var scrubCancels = 0

    func slideEngine(_ engine: SlideEngine, didBeginSlide target: EdgeAction) {
        begins.append(target)
    }

    func slideEngine(_ engine: SlideEngine, didUpdateSlide target: EdgeAction, level: Double, fine: Bool) {
        updates.append((target, level))
        updateFine.append(fine)
    }

    func slideEngine(_ engine: SlideEngine, didEndSlide target: EdgeAction, level: Double) {
        ends.append((target, level))
    }

    func slideEngine(_ engine: SlideEngine, didCancelSlide target: EdgeAction) {
        cancelledSlides.append(target)
    }

    func slideEngine(_ engine: SlideEngine, didTick target: EdgeAction, level: Double) {
        ticks.append((target, level))
    }

    func slideEngine(_ engine: SlideEngine, didRecognize command: MediaCommand) {
        commands.append(command)
    }

    func slideEngine(_ engine: SlideEngine, didRecognizeCornerAction action: CornerAction) {
        cornerActions.append(action)
    }

    func slideEngine(_ engine: SlideEngine, didRecognizeMiddleApp app: EdgeMiddleApp) {
        middleApps.append(app)
    }

    func slideEngineDidBeginScrub(_ engine: SlideEngine) {
        scrubBegins += 1
    }

    func slideEngine(_ engine: SlideEngine, didUpdateScrub offset: Double) {
        scrubUpdates.append(offset)
    }

    func slideEngine(_ engine: SlideEngine, didEndScrub offset: Double) {
        scrubEnds.append(offset)
    }

    func slideEngineDidCancelScrub(_ engine: SlideEngine) {
        scrubCancels += 1
    }
}

final class SlideEngineTests: XCTestCase {
    private func makeEngine(
        _ configure: (inout EngineConfiguration) -> Void = { _ in },
        modifiers: @escaping () -> ModifierState = { [] },
        isTyping: @escaping () -> Bool = { false }
    ) -> (SlideEngine, Recorder) {
        let engine = SlideEngine()
        var config = EngineConfiguration()
        configure(&config)
        engine.configuration = { config }
        engine.modifiers = modifiers
        engine.isTyping = isTyping
        let recorder = Recorder()
        engine.delegate = recorder
        return (engine, recorder)
    }

    /// Every edge gesture uses two fingers: finger 1 slides at (x, y) while
    /// finger 2 rests at the centre as the hold.
    private func frame(at time: TimeInterval, x: Double, y: Double, touching: Bool = true) -> TouchFrame {
        guard touching else {
            return TouchFrame(
                timestamp: time,
                contacts: [TouchContact(id: 1, x: x, y: y, isTouching: false)]
            )
        }
        return TouchFrame(timestamp: time, contacts: [
            TouchContact(id: 1, x: x, y: y, isTouching: true),
            TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)
        ])
    }

    private func singleFinger(at time: TimeInterval, x: Double, y: Double, touching: Bool = true) -> TouchFrame {
        TouchFrame(timestamp: time, contacts: [TouchContact(id: 1, x: x, y: y, isTouching: touching)])
    }

    private func lift(at time: TimeInterval) -> TouchFrame {
        TouchFrame(timestamp: time, contacts: [])
    }

    private func tapCorner(
        _ engine: SlideEngine,
        at time: TimeInterval,
        x: Double,
        y: Double,
        duration: TimeInterval = 0.05
    ) {
        engine.process(singleFinger(at: time, x: x, y: y))
        engine.process(singleFinger(at: time + duration, x: x, y: y))
        engine.process(lift(at: time + duration + 0.03))
    }

    private func doubleTapCorner(
        _ engine: SlideEngine,
        at time: TimeInterval,
        x: Double,
        y: Double
    ) {
        tapCorner(engine, at: time, x: x, y: y)
        tapCorner(engine, at: time + 0.15, x: x, y: y)
    }

    /// An off-centre point in each edge's middle region, clear of the corners.
    private func middlePoint(_ edge: Edge) -> (x: Double, y: Double) {
        switch edge {
        case .left: return (0.03, 0.70)
        case .right: return (0.97, 0.30)
        case .top: return (0.30, 0.97)
        case .bottom: return (0.70, 0.03)
        }
    }

    private func doubleTapMiddle(
        _ engine: SlideEngine,
        at time: TimeInterval,
        edge: Edge
    ) {
        let point = middlePoint(edge)
        doubleTapMiddle(engine, at: time, x: point.x, y: point.y)
    }

    private func doubleTapMiddle(
        _ engine: SlideEngine,
        at time: TimeInterval,
        x: Double,
        y: Double
    ) {
        tapCorner(engine, at: time, x: x, y: y)
        tapCorner(engine, at: time + 0.15, x: x, y: y)
    }

    func testRightHotEdgeChangesVolume() {
        var config = EngineConfiguration()
        config.currentVolume = 0.5
        let (engine, recorder) = makeEngine { $0 = config }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.4))
        engine.process(frame(at: 0.04, x: 0.95, y: 0.6))

        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5)
        XCTAssertEqual(recorder.ends.count, 0) // still touching
    }

    func testLeftHotEdgeChangesBrightness() {
        var config = EngineConfiguration()
        config.currentBrightness = 0.5
        let (engine, recorder) = makeEngine { $0 = config }

        engine.process(frame(at: 0.0, x: 0.05, y: 0.8))
        engine.process(frame(at: 0.02, x: 0.05, y: 0.6))

        XCTAssertEqual(recorder.begins, [.brightness])
        XCTAssertEqual(recorder.updates.last?.1 ?? 1, 0.25, accuracy: 0.001)
    }

    func testMiddleTouchIsIgnored() {
        let (engine, recorder) = makeEngine()
        engine.process(singleFinger(at: 0.0, x: 0.5, y: 0.5))
        engine.process(singleFinger(at: 0.02, x: 0.55, y: 0.55))
        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testThirdFingerCancelsSlide() {
        let (engine, recorder) = makeEngine()
        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.4))
        let threeFingers = TouchFrame(timestamp: 0.04, contacts: [
            TouchContact(id: 1, x: 0.95, y: 0.5, isTouching: true),
            TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true),
            TouchContact(id: 3, x: 0.3, y: 0.5, isTouching: true)
        ])
        engine.process(threeFingers)
        XCTAssertTrue(recorder.ends.isEmpty)
        XCTAssertEqual(recorder.cancelledSlides, [.volume])
    }

    func testLevelStopsAtBounds() {
        var config = EngineConfiguration()
        config.currentVolume = 0.9
        let (engine, recorder) = makeEngine { $0 = config }
        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 1.0))
        XCTAssertEqual(recorder.updates.last?.1 ?? 0, 1.0, accuracy: 0.001)
    }

    func testOneFingerDoubleTapTriggersDefaultActionForEachCorner() {
        let (engine, recorder) = makeEngine()
        let corners: [(x: Double, y: Double)] = [
            (0.05, 0.95), // top-left
            (0.95, 0.95), // top-right
            (0.05, 0.05), // bottom-left
            (0.95, 0.05)  // bottom-right
        ]
        for (index, point) in corners.enumerated() {
            doubleTapCorner(engine, at: Double(index) * 1.0, x: point.x, y: point.y)
        }

        XCTAssertEqual(
            recorder.cornerActions,
            [.lockScreen, .mute, .lowPowerMode, .showDesktop]
        )
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertEqual(recorder.scrubBegins, 0)
    }

    func testCornerActionsCanBeRemappedIndependently() {
        let (engine, recorder) = makeEngine {
            $0.topLeftCornerAction = .showDesktop
            $0.topRightCornerAction = .lockScreen
            $0.bottomLeftCornerAction = .mute
            $0.bottomRightCornerAction = .lowPowerMode
        }
        let points: [(x: Double, y: Double)] = [
            (0.05, 0.95),
            (0.95, 0.95),
            (0.05, 0.05),
            (0.95, 0.05)
        ]
        for (index, point) in points.enumerated() {
            doubleTapCorner(engine, at: Double(index) * 1.0, x: point.x, y: point.y)
        }

        XCTAssertEqual(
            recorder.cornerActions,
            [.showDesktop, .lockScreen, .mute, .lowPowerMode]
        )
    }

    func testDisabledCornerIgnoresDoubleTapWhileOtherCornersStillWork() {
        let (engine, recorder) = makeEngine {
            $0.topRightCornerEnabled = false
        }
        doubleTapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        doubleTapCorner(engine, at: 1.0, x: 0.05, y: 0.95)

        XCTAssertEqual(recorder.cornerActions, [.lockScreen])
    }

    func testSingleCornerTapDoesNotTrigger() {
        let (engine, recorder) = makeEngine()
        tapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testSlowCornerTapsDoNotTrigger() {
        let (engine, recorder) = makeEngine()
        for index in 0..<2 {
            let base = Double(index) * 0.6
            engine.process(singleFinger(at: base, x: 0.95, y: 0.95))
            engine.process(lift(at: base + 0.45))
        }
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testCornerDoubleTapOutsideWindowDoesNotTrigger() {
        let (engine, recorder) = makeEngine()
        tapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        tapCorner(engine, at: 0.6, x: 0.95, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testMovingCornerTapDoesNotTrigger() {
        let (engine, recorder) = makeEngine()
        // The first contact slides instead of tapping and must not count as
        // the first tap of a double-tap.
        engine.process(singleFinger(at: 0.0, x: 0.95, y: 0.95))
        engine.process(singleFinger(at: 0.02, x: 0.90, y: 0.95))
        engine.process(lift(at: 0.05))

        tapCorner(engine, at: 0.15, x: 0.95, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testSecondTapInDifferentCornerDoesNotTrigger() {
        let (engine, recorder) = makeEngine()
        tapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        tapCorner(engine, at: 0.15, x: 0.05, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testSecondFingerCancelsCornerTapAndPendingTap() {
        let (engine, recorder) = makeEngine()

        // A valid first tap leaves a pending tap.
        tapCorner(engine, at: 0.0, x: 0.95, y: 0.95)

        // The second attempt gains a second finger, so it is not a corner tap
        // and it clears the pending first tap.
        engine.process(singleFinger(at: 0.15, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.17, x: 0.95, y: 0.95))
        engine.process(lift(at: 0.20))

        // A lone tap afterwards only becomes pending; there is no double tap.
        tapCorner(engine, at: 0.30, x: 0.95, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testTwoFingerTapInCornerDoesNotTriggerCornerAction() {
        let (engine, recorder) = makeEngine()
        for index in 0..<2 {
            let base = Double(index) * 0.2
            engine.process(frame(at: base + 0.00, x: 0.95, y: 0.95))
            engine.process(frame(at: base + 0.04, x: 0.95, y: 0.95))
            engine.process(lift(at: base + 0.07))
        }
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testTwoFingerEdgeSlideStartingInCornerStillWorks() {
        let (engine, recorder) = makeEngine { $0.currentVolume = 0.5 }
        engine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.80))
        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertFalse(recorder.updates.isEmpty)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testBottomStripSwipeSendsNext() {
        let (engine, recorder) = makeEngine()
        engine.process(frame(at: 0.0, x: 0.8, y: 0.05))
        engine.process(frame(at: 0.02, x: 0.6, y: 0.05))
        engine.process(frame(at: 0.04, x: 0.4, y: 0.05))
        XCTAssertEqual(recorder.commands, [.next])
    }

    func testBottomStripReverseFlipsDirection() {
        let (engine, recorder) = makeEngine { $0.mediaStripReverse = true }
        engine.process(frame(at: 0.0, x: 0.2, y: 0.05))
        engine.process(frame(at: 0.04, x: 0.6, y: 0.05))
        XCTAssertEqual(recorder.commands, [.next])
    }

    func testDroppedContactKeepsSlideAlive() {
        let (engine, recorder) = makeEngine()
        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.4))
        // One stray frame with no contacts should not end the gesture.
        engine.process(TouchFrame(timestamp: 0.04, contacts: []))
        engine.process(frame(at: 0.05, x: 0.95, y: 0.55))
        XCTAssertEqual(recorder.begins.count, 1)
        XCTAssertEqual(recorder.ends.count, 0)
        XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5)
    }

    // MARK: - Fine control

    /// Slides the right edge by 3% of the trackpad after starting at volume
    /// 0.5 and 1× sensitivity: raw level 0.54, snapping to 9/16 normally and
    /// 35/64 with fine control.
    private func volumeLevelAfterSmallSlide(
        configure: (inout EngineConfiguration) -> Void = { _ in },
        modifiers: @escaping () -> ModifierState = { [] }
    ) -> Double? {
        let (engine, recorder) = makeEngine({
            $0.currentVolume = 0.5
            $0.sensitivity = 1.0
            configure(&$0)
        }, modifiers: modifiers)

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.23))
        return recorder.updates.last?.1
    }

    func testShiftOptionFineControlUsesFinerSteps() {
        let normal = volumeLevelAfterSmallSlide()
        let fine = volumeLevelAfterSmallSlide(modifiers: { [.shift, .option] })

        XCTAssertEqual(normal ?? -1, 9.0 / 16.0, accuracy: 0.0001)
        XCTAssertEqual(fine ?? -1, 35.0 / 64.0, accuracy: 0.0001)
    }

    func testShiftOrOptionAloneDoesNotEnableFineControl() {
        let shiftOnly = volumeLevelAfterSmallSlide(modifiers: { [.shift] })
        let optionOnly = volumeLevelAfterSmallSlide(modifiers: { [.option] })

        XCTAssertEqual(shiftOnly ?? -1, 9.0 / 16.0, accuracy: 0.0001)
        XCTAssertEqual(optionOnly ?? -1, 9.0 / 16.0, accuracy: 0.0001)
    }

    func testFineControlWithModifiersCanBeDisabled() {
        let disabled = volumeLevelAfterSmallSlide(
            configure: { $0.fineControlWithModifiers = false },
            modifiers: { [.shift, .option] }
        )

        XCTAssertEqual(disabled ?? -1, 9.0 / 16.0, accuracy: 0.0001)
    }

    func testPreciseSlidingUsesFineStepsWithoutModifiers() {
        let precise = volumeLevelAfterSmallSlide(configure: { $0.preciseSliding = true })

        XCTAssertEqual(precise ?? -1, 35.0 / 64.0, accuracy: 0.0001)
    }

    func testFineUpdateFlagFollowsModifiers() {
        let (normalEngine, normal) = makeEngine({ $0.currentVolume = 0.5 })
        normalEngine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        normalEngine.process(frame(at: 0.02, x: 0.95, y: 0.23))
        XCTAssertEqual(normal.updateFine.last, false)

        let (fineEngine, fine) = makeEngine(
            { $0.currentVolume = 0.5 },
            modifiers: { [.shift, .option] }
        )
        fineEngine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        fineEngine.process(frame(at: 0.02, x: 0.95, y: 0.23))
        XCTAssertEqual(fine.updateFine.last, true)

        let (preciseEngine, precise) = makeEngine {
            $0.currentVolume = 0.5
            $0.preciseSliding = true
        }
        preciseEngine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        preciseEngine.process(frame(at: 0.02, x: 0.95, y: 0.23))
        XCTAssertEqual(precise.updateFine.last, true)
    }

    // MARK: - Two-finger edge gestures

    private func twoFingers(at time: TimeInterval, slider: (Double, Double), hold: (Double, Double)?) -> TouchFrame {
        var contacts = [TouchContact(id: 1, x: slider.0, y: slider.1, isTouching: true)]
        if let hold {
            contacts.append(TouchContact(id: 2, x: hold.0, y: hold.1, isTouching: true))
        }
        return TouchFrame(timestamp: time, contacts: contacts)
    }

    func testTwoFingerSlideChangesVolume() {
        let (engine, recorder) = makeEngine { $0.currentVolume = 0.5 }

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.4), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.04, slider: (0.95, 0.6), hold: (0.5, 0.5)))

        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5)
    }

    func testBothFingersOnEdgesIsIgnored() {
        let (engine, recorder) = makeEngine()

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.05, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.6), hold: (0.05, 0.5)))
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testSlideEndsWhenSliderLifts() {
        let (engine, recorder) = makeEngine()

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.6), hold: (0.5, 0.5)))
        // Only the hold finger is left, for longer than the dropped-frame grace time.
        engine.process(TouchFrame(timestamp: 0.3, contacts: [TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)]))

        XCTAssertEqual(recorder.ends.count, 1)
    }

    func testSingleFingerSlideIsIgnoredOnEveryEdgeAndAction() {
        let edges: [(name: String, start: (Double, Double), end: (Double, Double))] = [
            ("left", (0.05, 0.2), (0.05, 0.6)),
            ("right", (0.95, 0.2), (0.95, 0.6)),
            ("top", (0.4, 0.95), (0.6, 0.95)),
            ("bottom", (0.4, 0.05), (0.6, 0.05))
        ]
        for action in EdgeAction.allCases {
            for edge in edges {
                let (engine, recorder) = makeEngine {
                    $0.leftEdge = action
                    $0.rightEdge = action
                    $0.topEdge = action
                    $0.bottomEdge = action
                    $0.tapToPlayEnabled = true
                }
                engine.process(singleFinger(at: 0.0, x: edge.start.0, y: edge.start.1))
                engine.process(singleFinger(at: 0.02, x: edge.end.0, y: edge.end.1))
                engine.process(lift(at: 0.04))

                XCTAssertTrue(recorder.begins.isEmpty, "\(action) on \(edge.name) edge")
                XCTAssertTrue(recorder.updates.isEmpty, "\(action) on \(edge.name) edge")
                XCTAssertEqual(recorder.scrubBegins, 0, "\(action) on \(edge.name) edge")
                XCTAssertTrue(recorder.scrubUpdates.isEmpty, "\(action) on \(edge.name) edge")
                XCTAssertTrue(recorder.commands.isEmpty, "\(action) on \(edge.name) edge")
                XCTAssertFalse(engine.isTrackingSlide, "\(action) on \(edge.name) edge")
            }
        }
    }

    func testOneFingerCornerDoubleTapTriggersActionWhileMiddleEdgeLaunchesApp() {
        let (engine, recorder) = makeEngine {
            $0.leftEdge = .media
            $0.tapToPlayEnabled = true
        }

        // One-finger double-tap in the top-right corner runs its action.
        doubleTapCorner(engine, at: 0.0, x: 0.95, y: 0.95)

        // A one-finger double-tap in the middle of a Media edge launches its
        // middle app without sending a Media play/pause command.
        for index in 0..<2 {
            let base = 1.0 + Double(index) * 0.2
            engine.process(singleFinger(at: base + 0.00, x: 0.05, y: 0.5))
            engine.process(singleFinger(at: base + 0.05, x: 0.05, y: 0.5, touching: false))
        }

        XCTAssertEqual(recorder.cornerActions, [.mute])
        XCTAssertEqual(recorder.middleApps, [.alacritty])
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertTrue(recorder.begins.isEmpty)
    }

    func testSidewaysSwipeFromEdgeDoesNotSlide() {
        let (engine, recorder) = makeEngine { $0.currentVolume = 0.5 }

        // Mostly sideways with a little vertical drift.
        engine.process(frame(at: 0.0, x: 0.95, y: 0.40))
        engine.process(frame(at: 0.02, x: 0.85, y: 0.42))
        engine.process(frame(at: 0.04, x: 0.70, y: 0.45))
        engine.process(frame(at: 0.06, x: 0.55, y: 0.50))
        XCTAssertTrue(recorder.begins.isEmpty)
    }

    // MARK: - Paused apps

    func testPausedConfigurationIgnoresGestures() {
        let (engine, recorder) = makeEngine { $0.paused = true }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        engine.process(frame(at: 0.04, x: 0.8, y: 0.05))
        engine.process(frame(at: 0.06, x: 0.4, y: 0.05))
        for corner in Corner.allCases {
            let clock = 1.0 + Double(Corner.allCases.firstIndex(of: corner) ?? 0)
            let point = cornerPoint(corner)
            doubleTapCorner(engine, at: clock, x: point.x, y: point.y)
        }
        for (index, edge) in Edge.allCases.enumerated() {
            doubleTapMiddle(engine, at: 10.0 + Double(index), edge: edge)
        }

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
        XCTAssertTrue(recorder.middleApps.isEmpty)
        XCTAssertFalse(engine.isTrackingSlide)
    }

    private func cornerPoint(_ corner: Corner) -> (x: Double, y: Double) {
        switch corner {
        case .topLeft: return (0.05, 0.95)
        case .topRight: return (0.95, 0.95)
        case .bottomLeft: return (0.05, 0.05)
        case .bottomRight: return (0.95, 0.05)
        }
    }

    func testPausingMidSlideCancelsGestureAndDropsFurtherFrames() {
        let engine = SlideEngine()
        var config = EngineConfiguration()
        config.currentVolume = 0.5
        engine.configuration = { config }
        engine.modifiers = { [] }
        let recorder = Recorder()
        engine.delegate = recorder

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.4))
        XCTAssertTrue(engine.isTrackingSlide)
        let updatesBeforePause = recorder.updates.count

        config.paused = true
        engine.process(frame(at: 0.04, x: 0.95, y: 0.6))
        XCTAssertFalse(engine.isTrackingSlide)
        XCTAssertTrue(recorder.ends.isEmpty)
        XCTAssertEqual(recorder.cancelledSlides, [.volume])
        XCTAssertEqual(recorder.updates.count, updatesBeforePause)

        engine.process(frame(at: 0.06, x: 0.95, y: 0.8))
        XCTAssertEqual(recorder.updates.count, updatesBeforePause)
    }

    // MARK: - Top edge scrubbing

    func testTopEdgeScrubEmitsBeginUpdateAndEnd() {
        let (engine, recorder) = makeEngine()

        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.55, y: 0.95))

        XCTAssertEqual(recorder.scrubBegins, 1)
        XCTAssertEqual(recorder.scrubUpdates.last ?? 0, 0.15 / 0.75, accuracy: 0.0001)

        engine.process(TouchFrame(timestamp: 0.2, contacts: []))

        XCTAssertEqual(recorder.scrubEnds.count, 1)
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, 0.15 / 0.75, accuracy: 0.0001)
        XCTAssertEqual(recorder.scrubCancels, 0)
    }

    func testResettingScrubCancelsInsteadOfEnding() {
        let (engine, recorder) = makeEngine()

        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.55, y: 0.95))
        XCTAssertTrue(engine.isTrackingSlide)

        engine.reset()

        XCTAssertEqual(recorder.scrubCancels, 1)
        XCTAssertTrue(recorder.scrubEnds.isEmpty)
        XCTAssertFalse(engine.isTrackingSlide)
    }

    func testPausingMidScrubCancelsInsteadOfEnding() {
        let engine = SlideEngine()
        var config = EngineConfiguration()
        engine.configuration = { config }
        engine.modifiers = { [] }
        let recorder = Recorder()
        engine.delegate = recorder

        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.55, y: 0.95))
        XCTAssertTrue(engine.isTrackingSlide)
        let updatesBeforePause = recorder.scrubUpdates.count

        config.paused = true
        engine.process(frame(at: 0.04, x: 0.65, y: 0.95))

        XCTAssertFalse(engine.isTrackingSlide)
        XCTAssertEqual(recorder.scrubCancels, 1)
        XCTAssertTrue(recorder.scrubEnds.isEmpty)
        XCTAssertEqual(recorder.scrubUpdates.count, updatesBeforePause)

        engine.process(frame(at: 0.06, x: 0.75, y: 0.95))
        XCTAssertEqual(recorder.scrubUpdates.count, updatesBeforePause)
    }

    func testTwoFingerSwipeMovingBothFingersIsIgnored() {
        let (engine, recorder) = makeEngine()

        // Both fingers move to the left together, with some vertical drift.
        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.40), hold: (0.60, 0.40)))
        engine.process(twoFingers(at: 0.02, slider: (0.90, 0.43), hold: (0.55, 0.43)))
        engine.process(twoFingers(at: 0.04, slider: (0.80, 0.47), hold: (0.45, 0.47)))
        engine.process(twoFingers(at: 0.06, slider: (0.70, 0.52), hold: (0.35, 0.52)))
        XCTAssertTrue(recorder.begins.isEmpty)
    }

    // MARK: - Per-region enable switches

    func testDisabledLeftEdgeIgnoresSlide() {
        let (engine, recorder) = makeEngine { $0.leftEdgeEnabled = false }

        engine.process(frame(at: 0.0, x: 0.05, y: 0.8))
        engine.process(frame(at: 0.02, x: 0.05, y: 0.6))

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertFalse(engine.isTrackingSlide)
    }

    func testDisabledRightEdgeIgnoresSlideWhileLeftStillWorks() {
        let (engine, recorder) = makeEngine {
            $0.rightEdgeEnabled = false
            $0.currentBrightness = 0.5
        }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        XCTAssertTrue(recorder.begins.isEmpty)
        engine.process(TouchFrame(timestamp: 0.1, contacts: []))

        engine.process(frame(at: 0.2, x: 0.05, y: 0.8))
        engine.process(frame(at: 0.22, x: 0.05, y: 0.6))
        XCTAssertEqual(recorder.begins, [.brightness])
    }

    func testDisabledRightEdgeIgnoresTwoFingerSlideStartingInCorner() {
        let (engine, recorder) = makeEngine { $0.rightEdgeEnabled = false }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.80))
        engine.process(frame(at: 0.04, x: 0.95, y: 0.60))

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertTrue(recorder.cornerActions.isEmpty)
    }

    func testTwoFingerSlideRespectsDisabledEdge() {
        let (engine, recorder) = makeEngine {
            $0.leftEdgeEnabled = false
        }

        engine.process(twoFingers(at: 0.0, slider: (0.05, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.05, 0.6), hold: (0.5, 0.5)))
        XCTAssertTrue(recorder.begins.isEmpty)

        engine.process(twoFingers(at: 0.2, slider: (0.95, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.22, slider: (0.95, 0.6), hold: (0.5, 0.5)))
        XCTAssertEqual(recorder.begins, [.volume])
    }

    // MARK: - Region sensitivity

    func testTopEdgeScrubOffsetIsRelativeToInitialTouchPosition() {
        let (firstEngine, firstRecorder) = makeEngine()
        firstEngine.process(frame(at: 0.0, x: 0.25, y: 0.95))
        firstEngine.process(frame(at: 0.02, x: 0.40, y: 0.95))
        firstEngine.process(TouchFrame(timestamp: 0.2, contacts: []))

        let (secondEngine, secondRecorder) = makeEngine()
        secondEngine.process(frame(at: 0.0, x: 0.55, y: 0.95))
        secondEngine.process(frame(at: 0.02, x: 0.70, y: 0.95))
        secondEngine.process(TouchFrame(timestamp: 0.2, contacts: []))

        let expected = 0.15 / 0.75
        XCTAssertEqual(firstRecorder.scrubUpdates.last ?? 0, expected, accuracy: 0.0001)
        XCTAssertEqual(secondRecorder.scrubUpdates.last ?? 0, expected, accuracy: 0.0001)
        XCTAssertEqual(firstRecorder.scrubEnds.last ?? 0, expected, accuracy: 0.0001)
        XCTAssertEqual(secondRecorder.scrubEnds.last ?? 0, expected, accuracy: 0.0001)
    }

    func testTopEdgeScrubMovingLeftRewinds() {
        let (engine, recorder) = makeEngine()

        engine.process(frame(at: 0.0, x: 0.55, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.40, y: 0.95))
        engine.process(TouchFrame(timestamp: 0.2, contacts: []))

        let expected = -0.15 / 0.75
        XCTAssertEqual(recorder.scrubUpdates.last ?? 0, expected, accuracy: 0.0001)
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, expected, accuracy: 0.0001)
    }

    func testTopScrubUsesGlobalSensitivityForUpdateAndEnd() {
        let (engine, recorder) = makeEngine { $0.sensitivity = 2.0 }

        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.55, y: 0.95))
        engine.process(TouchFrame(timestamp: 0.2, contacts: []))

        let expected = 0.15 / 0.75 * 2.0
        XCTAssertEqual(recorder.scrubUpdates.last ?? 0, expected, accuracy: 0.0001)
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, expected, accuracy: 0.0001)
    }

    func testMediaStripUsesGlobalSensitivityToShortenSkipThreshold() {
        let (fastEngine, fastRecorder) = makeEngine { $0.sensitivity = 2.0 }
        fastEngine.process(frame(at: 0.0, x: 0.5, y: 0.05))
        fastEngine.process(frame(at: 0.02, x: 0.46, y: 0.05))
        XCTAssertEqual(fastRecorder.commands, [.next])

        let (defaultEngine, defaultRecorder) = makeEngine()
        defaultEngine.process(frame(at: 0.0, x: 0.5, y: 0.05))
        defaultEngine.process(frame(at: 0.02, x: 0.46, y: 0.05))
        XCTAssertTrue(defaultRecorder.commands.isEmpty)
    }

    func testLowerGlobalSensitivityRequiresLongerMediaSwipe() {
        let (engine, recorder) = makeEngine { $0.sensitivity = 0.5 }

        engine.process(frame(at: 0.0, x: 0.7, y: 0.05))
        engine.process(frame(at: 0.02, x: 0.6, y: 0.05))
        XCTAssertTrue(recorder.commands.isEmpty, "0.10 of the width is below the 0.12 threshold")

        engine.process(frame(at: 0.04, x: 0.55, y: 0.05))
        XCTAssertEqual(recorder.commands, [.next])
    }

    func testGlobalSensitivityScalesSideEdgeSlides() {
        let (slowEngine, slowRecorder) = makeEngine {
            $0.currentVolume = 0.5
            $0.sensitivity = 0.5
        }
        slowEngine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        slowEngine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        let slowLevel = slowRecorder.updates.last?.1 ?? 0

        let (fastEngine, fastRecorder) = makeEngine {
            $0.currentVolume = 0.5
            $0.sensitivity = 2.0
        }
        fastEngine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        fastEngine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        let fastLevel = fastRecorder.updates.last?.1 ?? 0

        XCTAssertGreaterThan(fastLevel, slowLevel)
    }

    // MARK: - Unified edge actions

    func testTopAndBottomEdgesChangeAssignedSlidersHorizontally() {
        let (engine, recorder) = makeEngine {
            $0.topEdge = .volume
            $0.bottomEdge = .brightness
            $0.currentVolume = 0.5
            $0.currentBrightness = 0.5
        }

        // Top edge assigned Volume: left-to-right increases.
        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.6, y: 0.95))
        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5)
        engine.process(lift(at: 0.3))
        XCTAssertEqual(recorder.ends.last?.0, .volume)

        // Bottom edge assigned Brightness: right-to-left decreases.
        engine.process(frame(at: 1.0, x: 0.6, y: 0.05))
        engine.process(frame(at: 1.02, x: 0.4, y: 0.05))
        XCTAssertEqual(recorder.begins.last, .brightness)
        XCTAssertLessThan(recorder.updates.last?.1 ?? 1, 0.5)
    }

    func testVolumeCanBeAssignedToEveryEdge() {
        let edges: [(name: String, start: (Double, Double), end: (Double, Double))] = [
            ("left", (0.05, 0.2), (0.05, 0.4)),
            ("right", (0.95, 0.2), (0.95, 0.4)),
            ("top", (0.4, 0.95), (0.6, 0.95)),
            ("bottom", (0.4, 0.05), (0.6, 0.05))
        ]
        for edge in edges {
            let (engine, recorder) = makeEngine {
                $0.leftEdge = .volume
                $0.rightEdge = .volume
                $0.topEdge = .volume
                $0.bottomEdge = .volume
                $0.currentVolume = 0.5
            }
            engine.process(frame(at: 0.0, x: edge.start.0, y: edge.start.1))
            engine.process(frame(at: 0.02, x: edge.end.0, y: edge.end.1))
            XCTAssertEqual(recorder.begins, [.volume], edge.name)
            XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5, edge.name)
        }
    }

    func testMediaOnSideEdgesFollowsVerticalDirectionAndReverse() {
        for x in [0.05, 0.95] {
            let (upEngine, upRecorder) = makeEngine {
                $0.leftEdge = .media
                $0.rightEdge = .media
            }
            upEngine.process(frame(at: 0.0, x: x, y: 0.4))
            upEngine.process(frame(at: 0.02, x: x, y: 0.6))
            XCTAssertEqual(upRecorder.commands, [.next], "up at x=\(x)")

            let (downEngine, downRecorder) = makeEngine {
                $0.leftEdge = .media
                $0.rightEdge = .media
            }
            downEngine.process(frame(at: 0.0, x: x, y: 0.6))
            downEngine.process(frame(at: 0.02, x: x, y: 0.4))
            XCTAssertEqual(downRecorder.commands, [.previous], "down at x=\(x)")

            let (reverseEngine, reverseRecorder) = makeEngine {
                $0.leftEdge = .media
                $0.rightEdge = .media
                $0.mediaStripReverse = true
            }
            reverseEngine.process(frame(at: 0.0, x: x, y: 0.4))
            reverseEngine.process(frame(at: 0.02, x: x, y: 0.6))
            XCTAssertEqual(reverseRecorder.commands, [.previous], "reverse up at x=\(x)")
        }
    }

    func testMediaOnTopAndBottomEdgesFollowsHorizontalDirectionAndReverse() {
        for y in [0.05, 0.95] {
            let (nextEngine, nextRecorder) = makeEngine {
                $0.topEdge = .media
                $0.bottomEdge = .media
            }
            nextEngine.process(frame(at: 0.0, x: 0.6, y: y))
            nextEngine.process(frame(at: 0.02, x: 0.4, y: y))
            XCTAssertEqual(nextRecorder.commands, [.next], "left at y=\(y)")

            let (previousEngine, previousRecorder) = makeEngine {
                $0.topEdge = .media
                $0.bottomEdge = .media
            }
            previousEngine.process(frame(at: 0.0, x: 0.4, y: y))
            previousEngine.process(frame(at: 0.02, x: 0.6, y: y))
            XCTAssertEqual(previousRecorder.commands, [.previous], "right at y=\(y)")

            let (reverseEngine, reverseRecorder) = makeEngine {
                $0.topEdge = .media
                $0.bottomEdge = .media
                $0.mediaStripReverse = true
            }
            reverseEngine.process(frame(at: 0.0, x: 0.6, y: y))
            reverseEngine.process(frame(at: 0.02, x: 0.4, y: y))
            XCTAssertEqual(reverseRecorder.commands, [.previous], "reverse left at y=\(y)")
        }
    }

    func testSeekOnSideAndBottomEdgesFollowsEdgeAxis() {
        let (engine, recorder) = makeEngine {
            $0.leftEdge = .seek
            $0.rightEdge = .seek
            $0.bottomEdge = .seek
            $0.sensitivity = 1.0
        }

        // Left edge upwards advances.
        engine.process(frame(at: 0.0, x: 0.05, y: 0.4))
        engine.process(frame(at: 0.02, x: 0.05, y: 0.55))
        engine.process(lift(at: 0.3))
        XCTAssertEqual(recorder.scrubBegins, 1)
        XCTAssertEqual(recorder.scrubUpdates.last ?? 0, 0.15 / 0.75, accuracy: 0.0001)
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, 0.15 / 0.75, accuracy: 0.0001)

        // Right edge downwards rewinds.
        engine.process(frame(at: 1.0, x: 0.95, y: 0.6))
        engine.process(frame(at: 1.02, x: 0.95, y: 0.45))
        engine.process(lift(at: 1.3))
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, -0.15 / 0.75, accuracy: 0.0001)

        // Bottom edge left-to-right advances.
        engine.process(frame(at: 2.0, x: 0.4, y: 0.05))
        engine.process(frame(at: 2.02, x: 0.55, y: 0.05))
        engine.process(lift(at: 2.3))
        XCTAssertEqual(recorder.scrubEnds.last ?? 0, 0.15 / 0.75, accuracy: 0.0001)
    }

    func testDisabledTopAndBottomEdgesIgnoreGestures() {
        let (engine, recorder) = makeEngine {
            $0.topEdgeEnabled = false
            $0.bottomEdgeEnabled = false
        }

        engine.process(frame(at: 0.0, x: 0.4, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.6, y: 0.95))
        engine.process(lift(at: 0.3))
        engine.process(frame(at: 0.4, x: 0.4, y: 0.05))
        engine.process(frame(at: 0.42, x: 0.6, y: 0.05))
        engine.process(lift(at: 0.7))

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertEqual(recorder.scrubBegins, 0)
        XCTAssertTrue(recorder.scrubUpdates.isEmpty)
        XCTAssertTrue(recorder.commands.isEmpty)
    }

    func testTwoFingerSlideWorksOnTopAndBottomEdges() {
        let (topEngine, topRecorder) = makeEngine {
            $0.topEdge = .volume
            $0.currentVolume = 0.5
        }
        topEngine.process(twoFingers(at: 0.0, slider: (0.4, 0.95), hold: (0.5, 0.5)))
        topEngine.process(twoFingers(at: 0.02, slider: (0.55, 0.95), hold: (0.5, 0.5)))
        topEngine.process(twoFingers(at: 0.04, slider: (0.7, 0.95), hold: (0.5, 0.5)))
        XCTAssertEqual(topRecorder.begins, [.volume])
        XCTAssertGreaterThan(topRecorder.updates.last?.1 ?? 0, 0.5)

        let (bottomEngine, bottomRecorder) = makeEngine {
            $0.bottomEdge = .brightness
            $0.currentBrightness = 0.5
        }
        bottomEngine.process(twoFingers(at: 0.0, slider: (0.4, 0.05), hold: (0.5, 0.5)))
        bottomEngine.process(twoFingers(at: 0.02, slider: (0.55, 0.05), hold: (0.5, 0.5)))
        bottomEngine.process(twoFingers(at: 0.04, slider: (0.7, 0.05), hold: (0.5, 0.5)))
        XCTAssertEqual(bottomRecorder.begins, [.brightness])
        XCTAssertGreaterThan(bottomRecorder.updates.last?.1 ?? 0, 0.5)
    }

    func testTwoFingerSlideStartingInCornerUsesRightEdgeAction() {
        let (seekEngine, seekRecorder) = makeEngine {
            $0.rightEdge = .seek
            $0.sensitivity = 1.0
        }
        seekEngine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        seekEngine.process(frame(at: 0.02, x: 0.95, y: 0.85))
        XCTAssertEqual(seekRecorder.scrubBegins, 1)
        XCTAssertEqual(seekRecorder.scrubUpdates.last ?? 0, -0.10 / 0.75, accuracy: 0.0001)
        XCTAssertTrue(seekRecorder.cornerActions.isEmpty)

        let (mediaEngine, mediaRecorder) = makeEngine {
            $0.rightEdge = .media
        }
        mediaEngine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        mediaEngine.process(frame(at: 0.02, x: 0.95, y: 0.85))
        XCTAssertEqual(mediaRecorder.commands, [.previous])
        XCTAssertTrue(mediaRecorder.cornerActions.isEmpty)
    }

    func testDoubleTapMediaOnNonBottomEdgePlaysOrPauses() {
        let (engine, recorder) = makeEngine {
            $0.leftEdge = .media
            $0.tapToPlayEnabled = true
            $0.leftMiddleEnabled = false
        }

        for index in 0..<2 {
            let base = Double(index) * 0.2
            engine.process(frame(at: base + 0.00, x: 0.05, y: 0.5))
            engine.process(frame(at: base + 0.05, x: 0.05, y: 0.5, touching: false))
        }
        XCTAssertEqual(recorder.commands, [.playPause])
        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    // MARK: - Edge-middle double-taps

    func testMiddleDoubleTapLaunchesDefaultAppForEachEdge() {
        let (engine, recorder) = makeEngine()
        let order: [Edge] = [.top, .bottom, .left, .right]
        for (index, edge) in order.enumerated() {
            doubleTapMiddle(engine, at: Double(index) * 1.0, edge: edge)
        }

        XCTAssertEqual(recorder.middleApps, [.finder, .music, .alacritty, .safari])
        XCTAssertTrue(recorder.cornerActions.isEmpty)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertEqual(recorder.scrubBegins, 0)
    }

    func testMiddleDoubleTapWorksNearCornerBoundariesOffCenter() {
        let (engine, recorder) = makeEngine()
        let points: [(x: Double, y: Double)] = [
            (0.20, 0.85), // top, just clear of the top-left corner
            (0.80, 0.15), // bottom, just clear of the bottom-right corner
            (0.17, 0.80), // left, just below the top-left corner
            (0.83, 0.20)  // right, just above the bottom-right corner
        ]
        for (index, point) in points.enumerated() {
            doubleTapMiddle(engine, at: Double(index) * 1.0, x: point.x, y: point.y)
        }

        XCTAssertEqual(recorder.middleApps, [.finder, .music, .alacritty, .safari])
    }

    func testMiddleDoubleTapWorksWithPreExistingRestingFinger() {
        let (engine, recorder) = makeEngine()
        let hold = TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)
        let point = middlePoint(.right)
        engine.process(TouchFrame(timestamp: 0.0, contacts: [hold]))

        for index in 0..<2 {
            let base = 0.2 + Double(index) * 0.15
            engine.process(TouchFrame(timestamp: base, contacts: [
                TouchContact(id: 1, x: point.x, y: point.y, isTouching: true),
                hold
            ]))
            engine.process(TouchFrame(timestamp: base + 0.05, contacts: [hold]))
        }
        engine.process(lift(at: 0.65))

        XCTAssertEqual(recorder.middleApps, [.safari])
    }

    func testMiddleDoubleTapWorksWithSimultaneousTwoFingers() {
        let (engine, recorder) = makeEngine()
        let point = middlePoint(.left)
        for index in 0..<2 {
            let base = Double(index) * 0.15
            engine.process(frame(at: base, x: point.x, y: point.y))
            engine.process(frame(at: base + 0.04, x: point.x, y: point.y))
            engine.process(lift(at: base + 0.07))
        }

        XCTAssertEqual(recorder.middleApps, [.alacritty])
    }

    func testBottomQuarterOnlyDoesNotBlockSideMiddleDoubleTap() {
        let (engine, recorder) = makeEngine { $0.bottomQuarterOnly = true }
        doubleTapMiddle(engine, at: 0.0, edge: .left)

        XCTAssertEqual(recorder.middleApps, [.alacritty])
    }

    func testMiddleAppsCanBeRemappedAndDisabledIndependently() {
        let custom = EdgeMiddleApp(bundleIdentifier: "com.example.Editor", name: "Editor")
        let (engine, recorder) = makeEngine {
            $0.leftMiddleApp = custom
            $0.rightMiddleEnabled = false
            $0.topEdgeEnabled = false
        }
        doubleTapMiddle(engine, at: 0.0, edge: .right)
        doubleTapMiddle(engine, at: 1.0, edge: .top)
        doubleTapMiddle(engine, at: 2.0, edge: .left)
        doubleTapMiddle(engine, at: 3.0, edge: .bottom)

        XCTAssertEqual(recorder.middleApps, [custom, .music])
    }

    func testMiddleDoubleTapIsSeparateFromCornerActions() {
        let (engine, recorder) = makeEngine()
        doubleTapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        doubleTapMiddle(engine, at: 1.0, edge: .top)

        XCTAssertEqual(recorder.cornerActions, [.mute])
        XCTAssertEqual(recorder.middleApps, [.finder])
    }

    func testSlowMiddleTapsDoNotLaunch() {
        let (engine, recorder) = makeEngine()
        let point = middlePoint(.top)
        for index in 0..<2 {
            let base = Double(index) * 0.6
            engine.process(singleFinger(at: base, x: point.x, y: point.y))
            engine.process(singleFinger(at: base + 0.45, x: point.x, y: point.y))
            engine.process(lift(at: base + 0.48))
        }

        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    func testMiddleDoubleTapOutsideWindowDoesNotLaunch() {
        let (engine, recorder) = makeEngine()
        let point = middlePoint(.bottom)
        tapCorner(engine, at: 0.0, x: point.x, y: point.y)
        tapCorner(engine, at: 0.6, x: point.x, y: point.y)

        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    func testMovingMiddleTapDoesNotLaunch() {
        let (engine, recorder) = makeEngine()
        let point = middlePoint(.left)
        engine.process(singleFinger(at: 0.0, x: point.x, y: point.y))
        engine.process(singleFinger(at: 0.02, x: point.x + 0.08, y: point.y))
        engine.process(lift(at: 0.05))

        // The moving tap must not count as the first half of a double-tap.
        tapCorner(engine, at: 0.15, x: point.x, y: point.y)
        XCTAssertTrue(recorder.middleApps.isEmpty)

        // A normal double-tap still works afterwards.
        doubleTapMiddle(engine, at: 1.0, edge: .left)
        XCTAssertEqual(recorder.middleApps, [.alacritty])
    }

    func testMiddleDoubleTapAcrossDifferentEdgesDoesNotLaunch() {
        let (engine, recorder) = makeEngine()
        let left = middlePoint(.left)
        let top = middlePoint(.top)
        tapCorner(engine, at: 0.0, x: left.x, y: left.y)
        tapCorner(engine, at: 0.15, x: top.x, y: top.y)

        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    func testTapOutsideMiddleBreaksPendingMiddleDoubleTap() {
        let (engine, recorder) = makeEngine()
        let point = middlePoint(.left)
        tapCorner(engine, at: 0.0, x: point.x, y: point.y)
        tapCorner(engine, at: 0.15, x: 0.5, y: 0.5)
        tapCorner(engine, at: 0.30, x: point.x, y: point.y)

        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    func testThirdFingerCancelsMiddleTapAndPendingTap() {
        let (engine, recorder) = makeEngine { $0.tripleTapEnabled = false }
        let point = middlePoint(.left)
        tapCorner(engine, at: 0.0, x: point.x, y: point.y)

        engine.process(singleFinger(at: 0.15, x: point.x, y: point.y))
        engine.process(TouchFrame(timestamp: 0.17, contacts: [
            TouchContact(id: 1, x: point.x, y: point.y, isTouching: true),
            TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true),
            TouchContact(id: 3, x: 0.6, y: 0.5, isTouching: true)
        ]))
        engine.process(lift(at: 0.20))

        tapCorner(engine, at: 0.30, x: point.x, y: point.y)
        XCTAssertTrue(recorder.middleApps.isEmpty)
    }

    func testMiddleAppTakesPrecedenceOverMediaDoubleTap() {
        let (engine, recorder) = makeEngine {
            $0.leftEdge = .media
            $0.tapToPlayEnabled = true
        }

        for index in 0..<2 {
            let base = Double(index) * 0.15
            engine.process(frame(at: base, x: 0.05, y: 0.5))
            engine.process(frame(at: base + 0.05, x: 0.05, y: 0.5))
            engine.process(lift(at: base + 0.08))
        }

        XCTAssertEqual(recorder.middleApps, [.alacritty])
        XCTAssertTrue(recorder.commands.isEmpty)
    }

    // MARK: - Typing cooldown

    private func threeFingers(at time: TimeInterval) -> TouchFrame {
        TouchFrame(timestamp: time, contacts: [
            TouchContact(id: 1, x: 0.40, y: 0.50, isTouching: true),
            TouchContact(id: 2, x: 0.50, y: 0.50, isTouching: true),
            TouchContact(id: 3, x: 0.60, y: 0.50, isTouching: true)
        ])
    }

    private func doubleTapMediaEdge(
        _ engine: SlideEngine,
        at time: TimeInterval
    ) {
        for index in 0..<2 {
            let base = time + Double(index) * 0.20
            engine.process(frame(at: base + 0.00, x: 0.05, y: 0.5))
            engine.process(frame(at: base + 0.05, x: 0.05, y: 0.5, touching: false))
        }
    }

    func testKeyboardActivityCooldownCutoff() {
        XCTAssertTrue(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0))
        XCTAssertTrue(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0.499))
        XCTAssertTrue(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0.999))
        XCTAssertFalse(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 1.0))
        XCTAssertFalse(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 5))
        XCTAssertFalse(KeyboardActivity.isTyping(secondsSinceLastKeyDown: -1))
        XCTAssertTrue(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0.49, cooldown: 0.75))
        XCTAssertFalse(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0.75, cooldown: 0.75))
        XCTAssertFalse(KeyboardActivity.isTyping(secondsSinceLastKeyDown: 0.1, cooldown: 0))

        let recent = KeyboardActivity(secondsSinceLastKeyDown: { 0.1 })
        let idle = KeyboardActivity(secondsSinceLastKeyDown: { 1.0 })
        XCTAssertTrue(recent.isTyping)
        XCTAssertFalse(idle.isTyping)
    }

    func testTypingCooldownSuppressesCornerDoubleTap() {
        var typing = true
        let (engine, recorder) = makeEngine(isTyping: { typing })

        doubleTapCorner(engine, at: 0.0, x: 0.95, y: 0.95)
        XCTAssertTrue(recorder.cornerActions.isEmpty)

        typing = false
        doubleTapCorner(engine, at: 1.0, x: 0.95, y: 0.95)
        XCTAssertEqual(recorder.cornerActions, [.mute])
    }

    func testTypingCooldownSuppressesMiddleAppDoubleTap() {
        var typing = true
        let (engine, recorder) = makeEngine(isTyping: { typing })

        doubleTapMiddle(engine, at: 0.0, edge: .right)
        XCTAssertTrue(recorder.middleApps.isEmpty)

        typing = false
        doubleTapMiddle(engine, at: 1.0, edge: .right)
        XCTAssertEqual(recorder.middleApps, [.safari])
    }

    func testTypingCooldownSuppressesMediaDoubleTapPlayPause() {
        var typing = true
        let (engine, recorder) = makeEngine({
            $0.leftEdge = .media
            $0.leftMiddleEnabled = false
            $0.tapToPlayEnabled = true
        }, isTyping: { typing })

        doubleTapMediaEdge(engine, at: 0.0)
        XCTAssertTrue(recorder.commands.isEmpty)

        typing = false
        doubleTapMediaEdge(engine, at: 1.0)
        XCTAssertEqual(recorder.commands, [.playPause])
    }

    func testTypingCooldownSuppressesThreeFingerTap() {
        var typing = true
        let (engine, recorder) = makeEngine(isTyping: { typing })

        engine.process(threeFingers(at: 0.0))
        engine.process(lift(at: 0.05))
        XCTAssertTrue(recorder.commands.isEmpty)

        typing = false
        engine.process(threeFingers(at: 1.0))
        engine.process(lift(at: 1.05))
        XCTAssertEqual(recorder.commands, [.playPause])
    }

    func testEdgeSlidesStillWorkDuringTypingCooldown() {
        let (engine, recorder) = makeEngine({ $0.currentVolume = 0.5 }, isTyping: { true })

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertFalse(recorder.updates.isEmpty)

        engine.process(lift(at: 0.3))
        engine.process(frame(at: 0.4, x: 0.8, y: 0.05))
        engine.process(frame(at: 0.42, x: 0.4, y: 0.05))
        XCTAssertEqual(recorder.commands, [.next])
    }

    func testContactHeldThroughTypingCooldownDoesNotBecomeThreeFingerTap() {
        var typing = true
        let (engine, recorder) = makeEngine(isTyping: { typing })

        engine.process(threeFingers(at: 0.0))
        engine.process(threeFingers(at: 0.02))
        typing = false
        // The same contacts are still down after the cooldown ends.
        engine.process(threeFingers(at: 0.05))
        engine.process(lift(at: 0.08))
        XCTAssertTrue(recorder.commands.isEmpty)

        // Once they lift, fresh touches are recognized normally.
        engine.process(threeFingers(at: 1.0))
        engine.process(lift(at: 1.05))
        XCTAssertEqual(recorder.commands, [.playPause])
    }
}
