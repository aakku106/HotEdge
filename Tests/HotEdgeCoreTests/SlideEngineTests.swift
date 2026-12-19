import CoreGraphics
import XCTest
@testable import HotEdgeCore

private final class Recorder: SlideEngineDelegate {
    var begins: [EdgeAction] = []
    var updates: [(EdgeAction, Double)] = []
    var ends: [(EdgeAction, Double)] = []
    var cancelledSlides: [EdgeAction] = []
    var ticks: [(EdgeAction, Double)] = []
    var commands: [MediaCommand] = []
    var scrubBegins = 0
    var scrubUpdates: [Double] = []
    var scrubEnds: [Double] = []
    var scrubCancels = 0

    func slideEngine(_ engine: SlideEngine, didBeginSlide target: EdgeAction) {
        begins.append(target)
    }

    func slideEngine(_ engine: SlideEngine, didUpdateSlide target: EdgeAction, level: Double) {
        updates.append((target, level))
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
    private func makeEngine(_ configure: (inout EngineConfiguration) -> Void = { _ in }) -> (SlideEngine, Recorder) {
        let engine = SlideEngine()
        var config = EngineConfiguration()
        config.mediaStripEnabled = true
        configure(&config)
        engine.configuration = { config }
        engine.modifiers = { [] }
        let recorder = Recorder()
        engine.delegate = recorder
        return (engine, recorder)
    }

    private func frame(at time: TimeInterval, x: Double, y: Double, touching: Bool = true) -> TouchFrame {
        TouchFrame(timestamp: time, contacts: [TouchContact(id: 1, x: x, y: y, isTouching: touching)])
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
        engine.process(frame(at: 0.0, x: 0.5, y: 0.5))
        engine.process(frame(at: 0.02, x: 0.55, y: 0.55))
        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testSecondFingerCancelsSlide() {
        let (engine, recorder) = makeEngine()
        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.4))
        let twoFingers = TouchFrame(timestamp: 0.04, contacts: [
            TouchContact(id: 1, x: 0.95, y: 0.5, isTouching: true),
            TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)
        ])
        engine.process(twoFingers)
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

    func testDoubleTapCornerMutes() {
        let (engine, recorder) = makeEngine()
        for index in 0..<2 {
            let base = Double(index) * 0.2
            engine.process(frame(at: base + 0.00, x: 0.95, y: 0.95))
            engine.process(frame(at: base + 0.05, x: 0.95, y: 0.95))
            engine.process(frame(at: base + 0.08, x: 0.95, y: 0.95, touching: false))
        }
        XCTAssertEqual(recorder.commands, [.mute])
    }

    func testSingleCornerTapDoesNotMute() {
        let (engine, recorder) = makeEngine()
        engine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.05, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.08, x: 0.95, y: 0.95, touching: false))
        XCTAssertTrue(recorder.commands.isEmpty)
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

    func testFineControlUsesQuarterSteps() {
        var config = EngineConfiguration()
        config.preciseSliding = true
        config.currentVolume = 0.5
        let (engine, recorder) = makeEngine { $0 = config }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.25))
        guard let level = recorder.updates.last?.1 else {
            return XCTFail("expected an update")
        }
        // Quarter steps land on multiples of 1/64.
        let scaled = level * 64
        XCTAssertEqual(scaled.rounded(), scaled, accuracy: 0.0001)
    }

    func testRequiredModifierBlocksSlide() {
        let engine = SlideEngine()
        var config = EngineConfiguration()
        config.requireModifier = .option
        engine.configuration = { config }
        engine.modifiers = { [] }
        let recorder = Recorder()
        engine.delegate = recorder

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    // MARK: - Second finger mode

    private func twoFingers(at time: TimeInterval, slider: (Double, Double), hold: (Double, Double)?) -> TouchFrame {
        var contacts = [TouchContact(id: 1, x: slider.0, y: slider.1, isTouching: true)]
        if let hold {
            contacts.append(TouchContact(id: 2, x: hold.0, y: hold.1, isTouching: true))
        }
        return TouchFrame(timestamp: time, contacts: contacts)
    }

    func testSecondFingerModeBlocksOneFingerSlide() {
        let (engine, recorder) = makeEngine { $0.requireModifier = .secondFinger }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.2))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.6))
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testSecondFingerModeAllowsSlideWhileHolding() {
        let (engine, recorder) = makeEngine {
            $0.requireModifier = .secondFinger
            $0.currentVolume = 0.5
        }

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.4), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.04, slider: (0.95, 0.6), hold: (0.5, 0.5)))

        XCTAssertEqual(recorder.begins, [.volume])
        XCTAssertGreaterThan(recorder.updates.last?.1 ?? 0, 0.5)
    }

    func testSecondFingerModeIgnoresBothFingersOnEdges() {
        let (engine, recorder) = makeEngine { $0.requireModifier = .secondFinger }

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.05, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.6), hold: (0.05, 0.5)))
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testSecondFingerModeEndsWhenSliderLifts() {
        let (engine, recorder) = makeEngine { $0.requireModifier = .secondFinger }

        engine.process(twoFingers(at: 0.0, slider: (0.95, 0.2), hold: (0.5, 0.5)))
        engine.process(twoFingers(at: 0.02, slider: (0.95, 0.6), hold: (0.5, 0.5)))
        // Only the hold finger is left, for longer than the dropped-frame grace time.
        engine.process(TouchFrame(timestamp: 0.3, contacts: [TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)]))

        XCTAssertEqual(recorder.ends.count, 1)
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
        for index in 0..<2 {
            let base = Double(index) * 0.2
            engine.process(frame(at: base + 0.00, x: 0.95, y: 0.95))
            engine.process(frame(at: base + 0.05, x: 0.95, y: 0.95))
            engine.process(frame(at: base + 0.08, x: 0.95, y: 0.95, touching: false))
        }

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
        XCTAssertTrue(recorder.commands.isEmpty)
        XCTAssertFalse(engine.isTrackingSlide)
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

    func testSecondFingerModeIgnoresTwoFingerSwipe() {
        let (engine, recorder) = makeEngine { $0.requireModifier = .secondFinger }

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

    func testDisabledRightEdgeBlocksCornerSlideFallback() {
        let (engine, recorder) = makeEngine { $0.rightEdgeEnabled = false }

        engine.process(frame(at: 0.0, x: 0.95, y: 0.95))
        engine.process(frame(at: 0.02, x: 0.95, y: 0.80))
        engine.process(frame(at: 0.04, x: 0.95, y: 0.60))

        XCTAssertTrue(recorder.begins.isEmpty)
        XCTAssertTrue(recorder.updates.isEmpty)
    }

    func testSecondFingerModeRespectsDisabledEdge() {
        let (engine, recorder) = makeEngine {
            $0.requireModifier = .secondFinger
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
}
