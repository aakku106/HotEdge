import CoreGraphics
import XCTest
@testable import HotEdgeCore

final class AppCoordinatorTests: XCTestCase {
    // MARK: - Stubs

    private final class StubAudio: AudioControlling {
        var level: Double
        var isMuted: Bool
        var onChange: (() -> Void)?
        private(set) var setLevels: [Double] = []
        private(set) var refreshCount = 0
        private(set) var toggleMuteCount = 0
        private(set) var isObserving = false

        init(level: Double = 0.5, isMuted: Bool = false) {
            self.level = level
            self.isMuted = isMuted
        }

        func setLevel(_ level: Double) {
            let clamped = min(max(level, 0), 1)
            setLevels.append(clamped)
            self.level = clamped
        }

        func toggleMute() {
            toggleMuteCount += 1
            isMuted.toggle()
        }

        func refresh() { refreshCount += 1 }
        func startObserving() { isObserving = true }
        func stopObserving() { isObserving = false }
    }

    private final class StubLevel: LevelController {
        var level: Double
        var isMuted = false
        private(set) var setLevels: [Double] = []
        private(set) var refreshCount = 0

        init(level: Double = 0.5) {
            self.level = level
        }

        func setLevel(_ level: Double) {
            let clamped = min(max(level, 0), 1)
            setLevels.append(clamped)
            self.level = clamped
        }

        func toggleMute() { isMuted.toggle() }
        func refresh() { refreshCount += 1 }
    }

    private struct HUDFill: Equatable {
        let edge: EdgeAction
        let level: Double
        let muted: Bool
    }

    private struct HUDScrub: Equatable {
        let position: Double
        let duration: Double
        let forward: Bool
    }

    private final class StubHUD: HUDControlling {
        private(set) var levels: [HUDFill] = []
        private(set) var scrubs: [HUDScrub] = []
        private(set) var media: [MediaSymbol] = []
        private(set) var messages: [String] = []
        private(set) var dismissCount = 0

        func show(edge: EdgeAction, level: Double, muted: Bool) {
            levels.append(HUDFill(edge: edge, level: level, muted: muted))
        }

        func showScrub(position: Double, duration: Double, forward: Bool) {
            scrubs.append(HUDScrub(position: position, duration: duration, forward: forward))
        }

        func showMedia(_ symbol: MediaSymbol) {
            media.append(symbol)
        }

        func showMessage(_ text: String) {
            messages.append(text)
        }

        func dismiss() {
            dismissCount += 1
        }
    }

    private final class StubFreezer: CursorFreezing {
        private let lock = NSLock()
        private var beginTotal = 0
        private var holdTotal = 0
        private var endTotal = 0
        var onHold: (() -> Void)?

        var beginCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return beginTotal
        }

        var holdCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return holdTotal
        }

        var endCount: Int {
            lock.lock()
            defer { lock.unlock() }
            return endTotal
        }

        func begin() {
            lock.lock()
            beginTotal += 1
            lock.unlock()
        }

        func hold() {
            lock.lock()
            holdTotal += 1
            lock.unlock()
            onHold?()
        }

        func end() {
            lock.lock()
            endTotal += 1
            lock.unlock()
        }
    }

    private enum SentMediaCommand: Equatable {
        case playPause
        case next
        case previous
        case volumeUp
        case volumeDown
        case brightnessUp
        case brightnessDown
        case mute
    }

    private struct SentKey: Equatable {
        let command: SentMediaCommand
        let fine: Bool
    }

    private final class StubMediaKeys: MediaKeySending {
        private(set) var sent: [SentKey] = []
        var sendSucceeds = true

        var commands: [SentMediaCommand] { sent.map(\.command) }
        var fineFlags: [Bool] { sent.map(\.fine) }

        func send(_ command: MediaKeyController.Command) {
            _ = send(command, fine: false)
        }

        @discardableResult
        func send(_ command: MediaKeyController.Command, fine: Bool) -> Bool {
            let mapped: SentMediaCommand
            switch command {
            case .playPause: mapped = .playPause
            case .next: mapped = .next
            case .previous: mapped = .previous
            case .volumeUp: mapped = .volumeUp
            case .volumeDown: mapped = .volumeDown
            case .brightnessUp: mapped = .brightnessUp
            case .brightnessDown: mapped = .brightnessDown
            case .mute: mapped = .mute
            }
            sent.append(SentKey(command: mapped, fine: fine))
            return sendSucceeds
        }
    }

    private final class StubSystemHUD {
        var isAvailable: Bool

        init(isAvailable: Bool) {
            self.isAvailable = isAvailable
        }
    }

    private final class StubNowPlaying: NowPlayingControlling {
        var respondsImmediately = false
        var response: NowPlayingController.Position?
        private(set) var pendingCompletions: [(NowPlayingController.Position?) -> Void] = []
        private(set) var seeks: [Double] = []

        func fetchPosition(_ completion: @escaping (NowPlayingController.Position?) -> Void) {
            if respondsImmediately {
                completion(response)
            } else {
                pendingCompletions.append(completion)
            }
        }

        func seek(to seconds: Double) {
            seeks.append(seconds)
        }

        func complete(with position: NowPlayingController.Position?) {
            guard !pendingCompletions.isEmpty else { return }
            let completion = pendingCompletions.removeFirst()
            completion(position)
        }
    }

    private final class StubHaptics: HapticPerforming {
        private(set) var ticks: [HapticStrength] = []
        private(set) var buzzes: [HapticStrength] = []

        func tick(_ strength: HapticStrength) { ticks.append(strength) }
        func buzz(_ strength: HapticStrength) { buzzes.append(strength) }
    }

    private final class StubSystemActions: SystemActionPerforming {
        var lockResult = true
        var showDesktopResult = true
        var lowPowerResult = true
        var completesLowPowerImmediately = true
        private(set) var lockCalls = 0
        private(set) var showDesktopCalls = 0
        private(set) var lowPowerCalls = 0
        private(set) var pendingLowPowerCompletions: [(Bool) -> Void] = []

        func lockScreen() -> Bool {
            lockCalls += 1
            return lockResult
        }

        func showDesktop() -> Bool {
            showDesktopCalls += 1
            return showDesktopResult
        }

        func enableLowPowerMode(completion: @escaping (Bool) -> Void) {
            lowPowerCalls += 1
            if completesLowPowerImmediately {
                completion(lowPowerResult)
            } else {
                pendingLowPowerCompletions.append(completion)
            }
        }

        func completeLowPower(with succeeded: Bool) {
            guard !pendingLowPowerCompletions.isEmpty else { return }
            let completion = pendingLowPowerCompletions.removeFirst()
            completion(succeeded)
        }
    }

    private final class StubAppLauncher: ApplicationLaunching {
        var succeeds = true
        var completesImmediately = true
        private(set) var launched: [EdgeMiddleApp] = []
        private(set) var pendingCompletions: [(Bool) -> Void] = []

        func launch(_ app: EdgeMiddleApp, completion: @escaping (Bool) -> Void) {
            launched.append(app)
            if completesImmediately {
                completion(succeeds)
            } else {
                pendingCompletions.append(completion)
            }
        }

        func complete(with succeeded: Bool) {
            guard !pendingCompletions.isEmpty else { return }
            let completion = pendingCompletions.removeFirst()
            completion(succeeded)
        }
    }

    private final class StubMusicSession: MusicSessionControlling {
        var sessions: [MusicSession] = []
        var togglePlayPauseResult = false
        private(set) var fetchCandidates: [[String]] = []
        private(set) var paused: [MusicSession] = []
        private(set) var resumed: [MusicSession] = []
        private(set) var toggledBundleIdentifiers: [String] = []

        func fetchSessions(
            candidateBundleIdentifiers: [String],
            completion: @escaping ([MusicSession]) -> Void
        ) {
            fetchCandidates.append(candidateBundleIdentifiers)
            completion(sessions)
        }

        func pause(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
            paused.append(session)
            mark(session, playing: false)
            completion(true)
        }

        func resume(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
            resumed.append(session)
            mark(session, playing: true)
            completion(true)
        }

        func togglePlayPause(for bundleIdentifier: String, completion: @escaping (Bool) -> Void) {
            toggledBundleIdentifiers.append(bundleIdentifier)
            completion(togglePlayPauseResult)
        }

        private func mark(_ session: MusicSession, playing: Bool) {
            for index in sessions.indices
            where sessions[index].bundleIdentifier == session.bundleIdentifier {
                sessions[index].isPlaying = playing
            }
        }
    }

    private final class StubYouTubeDetector: YouTubePlaybackDetecting {
        var status: YouTubePlaybackStatus?
        private(set) var fetchCount = 0

        func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
            fetchCount += 1
            completion(status)
        }
    }

    private final class StubPlaybackActivity: MusicPlaybackActivityObserving {
        var onChange: (() -> Void)?
        var isSupported = true
        var activeBundleIdentifiers: Set<String> = ["com.spotify.client", "com.apple.Safari"]

        func startObserving() {}
        func stopObserving() {}

        func setActive(_ bundleIdentifiers: Set<String>) {
            activeBundleIdentifiers = bundleIdentifiers
            onChange?()
        }
    }

    private final class StubKeyboardActivity {
        var secondsSinceLastKeyDown: TimeInterval = 10
    }

    private struct Harness {
        let coordinator: AppCoordinator
        let store: SettingsStore
        let audio: StubAudio
        let brightness: StubLevel
        let hud: StubHUD
        let freezer: StubFreezer
        let mediaKeys: StubMediaKeys
        let nowPlaying: StubNowPlaying
        let haptics: StubHaptics
        let systemActions: StubSystemActions
        let appLauncher: StubAppLauncher
        let musicSession: StubMusicSession
        let youTubeDetector: StubYouTubeDetector
        let playbackActivity: StubPlaybackActivity
        let keyboardActivity: StubKeyboardActivity
        let systemHUD: StubSystemHUD
    }

    // MARK: - Helpers

    private func makeHarness(
        systemHUD: Bool = false,
        configure: (SettingsStore) -> Void = { _ in }
    ) -> Harness {
        let suiteName = "HotEdgeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = SettingsStore(defaults: defaults)
        configure(store)

        let audio = StubAudio(level: 0.5)
        let brightness = StubLevel(level: 0.5)
        let hud = StubHUD()
        let freezer = StubFreezer()
        let mediaKeys = StubMediaKeys()
        let nowPlaying = StubNowPlaying()
        let haptics = StubHaptics()
        let systemActions = StubSystemActions()
        let appLauncher = StubAppLauncher()
        let musicSession = StubMusicSession()
        let youTubeDetector = StubYouTubeDetector()
        let playbackActivity = StubPlaybackActivity()
        let keyboardActivity = StubKeyboardActivity()
        let systemHUDState = StubSystemHUD(isAvailable: systemHUD)
        let coordinator = AppCoordinator(
            store: store,
            audio: audio,
            brightness: brightness,
            hud: hud,
            freezer: freezer,
            mediaKeys: mediaKeys,
            nowPlaying: nowPlaying,
            haptics: haptics,
            systemActions: systemActions,
            appLauncher: appLauncher,
            musicSession: musicSession,
            youTubeDetector: youTubeDetector,
            playbackActivity: playbackActivity,
            keyboardActivity: KeyboardActivity(
                secondsSinceLastKeyDown: { keyboardActivity.secondsSinceLastKeyDown }
            ),
            systemHUDAvailability: { systemHUDState.isAvailable }
        )
        return Harness(
            coordinator: coordinator,
            store: store,
            audio: audio,
            brightness: brightness,
            hud: hud,
            freezer: freezer,
            mediaKeys: mediaKeys,
            nowPlaying: nowPlaying,
            haptics: haptics,
            systemActions: systemActions,
            appLauncher: appLauncher,
            musicSession: musicSession,
            youTubeDetector: youTubeDetector,
            playbackActivity: playbackActivity,
            keyboardActivity: keyboardActivity,
            systemHUD: systemHUDState
        )
    }

    private func pausedStore(_ store: SettingsStore) {
        store.settings.addPausedApp(
            PausedApp(bundleIdentifier: "com.example.paused", name: "Paused")
        )
    }

    /// Every edge gesture uses two fingers: finger 1 slides at (x, y) and
    /// finger 2 rests at the centre as the hold.
    private func frame(at time: TimeInterval, x: Double, y: Double) -> TouchFrame {
        TouchFrame(
            timestamp: time,
            contacts: [
                TouchContact(id: 1, x: x, y: y, isTouching: true),
                TouchContact(id: 2, x: 0.5, y: 0.5, isTouching: true)
            ]
        )
    }

    private func singleFinger(at time: TimeInterval, x: Double, y: Double) -> TouchFrame {
        TouchFrame(
            timestamp: time,
            contacts: [TouchContact(id: 1, x: x, y: y, isTouching: true)]
        )
    }

    private func lift(at time: TimeInterval) -> TouchFrame {
        TouchFrame(timestamp: time, contacts: [])
    }

    private func doubleTapCorner(
        on coordinator: AppCoordinator,
        at time: TimeInterval,
        x: Double,
        y: Double
    ) {
        for index in 0..<2 {
            let base = time + Double(index) * 0.15
            coordinator.handle(singleFinger(at: base, x: x, y: y))
            coordinator.handle(lift(at: base + 0.05))
        }
    }

    private func doubleTapMiddle(
        on coordinator: AppCoordinator,
        at time: TimeInterval,
        x: Double,
        y: Double
    ) {
        doubleTapCorner(on: coordinator, at: time, x: x, y: y)
    }

    private func doubleTapMiddleWithTwoFingers(
        on coordinator: AppCoordinator,
        at time: TimeInterval,
        x: Double,
        y: Double
    ) {
        for index in 0..<2 {
            let base = time + Double(index) * 0.15
            coordinator.handle(frame(at: base, x: x, y: y))
            coordinator.handle(lift(at: base + 0.07))
        }
    }

    private func drainMainQueue() {
        let drained = expectation(description: "main queue drained")
        DispatchQueue.main.async { drained.fulfill() }
        wait(for: [drained], timeout: 2)
    }

    // MARK: - Two-finger gestures

    func testSingleFingerSlideIsIgnored() {
        let harness = makeHarness()
        let coordinator = harness.coordinator

        coordinator.handle(singleFinger(at: 0.0, x: 0.95, y: 0.2))
        coordinator.handle(singleFinger(at: 0.02, x: 0.95, y: 0.4))
        coordinator.handle(singleFinger(at: 0.04, x: 0.95, y: 0.6))
        coordinator.handle(lift(at: 0.2))
        drainMainQueue()

        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.freezer.beginCount, 0)
    }

    // MARK: - One-finger corner actions

    func testDefaultCornerDoubleTapsRunTheirActions() {
        let corners: [(corner: Corner, x: Double, y: Double)] = [
            (.topLeft, 0.05, 0.95),
            (.topRight, 0.95, 0.95),
            (.bottomLeft, 0.05, 0.05),
            (.bottomRight, 0.95, 0.05)
        ]

        for entry in corners {
            let harness = makeHarness()
            doubleTapCorner(
                on: harness.coordinator,
                at: 0.0,
                x: entry.x,
                y: entry.y
            )
            drainMainQueue()

            switch entry.corner {
            case .topLeft:
                XCTAssertEqual(harness.systemActions.lockCalls, 1)
                XCTAssertTrue(harness.hud.messages.isEmpty)
            case .topRight:
                XCTAssertEqual(harness.audio.toggleMuteCount, 1)
                XCTAssertTrue(harness.audio.isMuted)
                XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
                XCTAssertEqual(harness.hud.levels.last?.muted, true)
            case .bottomLeft:
                XCTAssertEqual(harness.systemActions.lowPowerCalls, 1)
                XCTAssertEqual(
                    harness.hud.messages,
                    ["Enabling Low Power Mode…", "Low Power Mode On"]
                )
            case .bottomRight:
                XCTAssertEqual(harness.systemActions.showDesktopCalls, 1)
                XCTAssertEqual(harness.hud.messages, ["Show Desktop"])
            }
            XCTAssertEqual(harness.haptics.buzzes, [.light])
            XCTAssertTrue(harness.haptics.ticks.isEmpty)
            XCTAssertEqual(harness.freezer.beginCount, 0)
        }
    }

    func testLockScreenFailureShowsMessage() {
        let harness = makeHarness()
        harness.systemActions.lockResult = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .lockScreen)
        drainMainQueue()

        XCTAssertEqual(harness.systemActions.lockCalls, 1)
        XCTAssertEqual(harness.hud.messages, ["Couldn't Lock Screen"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testShowDesktopFailureShowsMessage() {
        let harness = makeHarness()
        harness.systemActions.showDesktopResult = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .showDesktop)
        drainMainQueue()

        XCTAssertEqual(harness.systemActions.showDesktopCalls, 1)
        XCTAssertEqual(harness.hud.messages, ["Couldn't Show Desktop"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testLowPowerModeFailureShowsMessage() {
        let harness = makeHarness()
        harness.systemActions.lowPowerResult = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .lowPowerMode)
        drainMainQueue()

        XCTAssertEqual(harness.systemActions.lowPowerCalls, 1)
        XCTAssertEqual(
            harness.hud.messages,
            ["Enabling Low Power Mode…", "Couldn't Enable Low Power Mode"]
        )
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testLowPowerModeShowsProgressUntilAsyncCompletion() {
        let harness = makeHarness()
        harness.systemActions.completesLowPowerImmediately = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .lowPowerMode)
        drainMainQueue()

        XCTAssertEqual(harness.hud.messages, ["Enabling Low Power Mode…"])
        XCTAssertEqual(harness.systemActions.pendingLowPowerCompletions.count, 1)

        harness.systemActions.completeLowPower(with: true)
        drainMainQueue()

        XCTAssertEqual(
            harness.hud.messages,
            ["Enabling Low Power Mode…", "Low Power Mode On"]
        )
    }

    func testRemappedAndDisabledCornersRewireLiveGestures() {
        let harness = makeHarness { store in
            store.settings.topRightCornerAction = .showDesktop
            store.settings.topLeftCornerEnabled = false
        }
        harness.coordinator.settingsDidChange()

        doubleTapCorner(on: harness.coordinator, at: 0.0, x: 0.95, y: 0.95)
        doubleTapCorner(on: harness.coordinator, at: 1.0, x: 0.05, y: 0.95)
        drainMainQueue()

        XCTAssertEqual(harness.systemActions.showDesktopCalls, 1)
        XCTAssertEqual(harness.systemActions.lockCalls, 0)
        XCTAssertEqual(harness.audio.toggleMuteCount, 0)
        XCTAssertEqual(harness.hud.messages, ["Show Desktop"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testPauseDropsQueuedCornerActionEvenAfterResume() {
        let harness = makeHarness(configure: pausedStore)
        let coordinator = harness.coordinator

        doubleTapCorner(on: coordinator, at: 0.0, x: 0.95, y: 0.95)
        coordinator.refreshPausedState(for: "com.example.paused")
        coordinator.refreshPausedState(for: "com.example.other")
        drainMainQueue()

        XCTAssertEqual(harness.audio.toggleMuteCount, 0)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertTrue(harness.haptics.buzzes.isEmpty)

        doubleTapCorner(on: coordinator, at: 1.0, x: 0.95, y: 0.95)
        drainMainQueue()

        XCTAssertEqual(harness.audio.toggleMuteCount, 1)
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    // MARK: - Edge-middle app launches

    func testDefaultMiddleDoubleTapsLaunchTheirApps() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        let points: [(x: Double, y: Double)] = [
            (0.5, 0.95), // top -> Finder
            (0.5, 0.05), // bottom -> Music
            (0.03, 0.5), // left -> Alacritty
            (0.97, 0.5)  // right -> Safari
        ]
        for (index, point) in points.enumerated() {
            doubleTapMiddle(on: coordinator, at: Double(index), x: point.x, y: point.y)
            drainMainQueue()
        }

        XCTAssertEqual(harness.appLauncher.launched, [.finder, .music, .alacritty, .safari])
        XCTAssertEqual(
            harness.hud.messages,
            ["Opening Finder", "Opening Music", "Opening Alacritty", "Opening Safari"]
        )
        XCTAssertEqual(harness.haptics.buzzes, [.light, .light, .light, .light])
        XCTAssertTrue(harness.haptics.ticks.isEmpty)
        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
        XCTAssertTrue(harness.mediaKeys.commands.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.freezer.beginCount, 0)
    }

    func testMiddleDoubleTapWorksWithTwoFingers() {
        let harness = makeHarness()
        doubleTapMiddleWithTwoFingers(
            on: harness.coordinator,
            at: 0.0,
            x: 0.97,
            y: 0.5
        )
        drainMainQueue()

        XCTAssertEqual(harness.appLauncher.launched, [.safari])
        XCTAssertEqual(harness.hud.messages, ["Opening Safari"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
        XCTAssertTrue(harness.mediaKeys.commands.isEmpty)
    }

    func testRemappedDisabledAndEdgeDisabledMiddleAppsRewireLiveGestures() {
        let custom = EdgeMiddleApp(bundleIdentifier: "com.example.Editor", name: "Editor")
        let harness = makeHarness { store in
            store.settings.setMiddleApp(custom, for: .left)
            store.settings.setMiddleEnabled(false, for: .right)
            store.settings.setEdgeEnabled(false, for: .top)
        }
        let coordinator = harness.coordinator
        coordinator.settingsDidChange()

        doubleTapMiddle(on: coordinator, at: 0.0, x: 0.03, y: 0.5)
        drainMainQueue()
        doubleTapMiddle(on: coordinator, at: 1.0, x: 0.97, y: 0.5)
        drainMainQueue()
        doubleTapMiddle(on: coordinator, at: 2.0, x: 0.5, y: 0.95)
        drainMainQueue()
        doubleTapMiddle(on: coordinator, at: 3.0, x: 0.5, y: 0.05)
        drainMainQueue()

        XCTAssertEqual(harness.appLauncher.launched, [custom, .music])
        XCTAssertEqual(harness.hud.messages, ["Opening Editor", "Opening Music"])
        XCTAssertEqual(harness.haptics.buzzes, [.light, .light])
    }

    func testMiddleAppFailureShowsMessage() {
        let harness = makeHarness()
        harness.appLauncher.succeeds = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeMiddleApp: .safari)
        drainMainQueue()

        XCTAssertEqual(harness.appLauncher.launched, [.safari])
        XCTAssertEqual(harness.hud.messages, ["Opening Safari", "Couldn't Open Safari"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testMiddleAppShowsOpeningUntilAsyncCompletion() {
        let harness = makeHarness()
        harness.appLauncher.completesImmediately = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeMiddleApp: .finder)
        drainMainQueue()

        XCTAssertEqual(harness.appLauncher.launched, [.finder])
        XCTAssertEqual(harness.hud.messages, ["Opening Finder"])
        XCTAssertEqual(harness.appLauncher.pendingCompletions.count, 1)

        harness.appLauncher.complete(with: false)
        drainMainQueue()

        XCTAssertEqual(harness.hud.messages, ["Opening Finder", "Couldn't Open Finder"])
    }

    func testStaleMiddleAppFailureDoesNotOverwriteNewerAction() {
        let harness = makeHarness()
        harness.appLauncher.completesImmediately = false
        harness.coordinator.slideEngine(SlideEngine(), didRecognizeMiddleApp: .finder)
        drainMainQueue()
        XCTAssertEqual(harness.appLauncher.pendingCompletions.count, 1)

        harness.coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .showDesktop)
        drainMainQueue()
        harness.appLauncher.complete(with: false)
        drainMainQueue()

        XCTAssertEqual(harness.hud.messages, ["Opening Finder", "Show Desktop"])
    }

    func testPauseDropsQueuedMiddleAppLaunchEvenAfterResume() {
        let harness = makeHarness(configure: pausedStore)
        let coordinator = harness.coordinator

        doubleTapMiddle(on: coordinator, at: 0.0, x: 0.97, y: 0.5)
        coordinator.refreshPausedState(for: "com.example.paused")
        coordinator.refreshPausedState(for: "com.example.other")
        drainMainQueue()

        XCTAssertTrue(harness.appLauncher.launched.isEmpty)
        XCTAssertTrue(harness.hud.messages.isEmpty)
        XCTAssertTrue(harness.haptics.buzzes.isEmpty)

        doubleTapMiddle(on: coordinator, at: 1.0, x: 0.97, y: 0.5)
        drainMainQueue()

        XCTAssertEqual(harness.appLauncher.launched, [.safari])
        XCTAssertEqual(harness.hud.messages, ["Opening Safari"])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    // MARK: - Typing cooldown

    func testRecentTypingSuppressesMiddleAppLaunchUntilCooldownEnds() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        harness.keyboardActivity.secondsSinceLastKeyDown = 0.1

        doubleTapMiddle(on: coordinator, at: 0.0, x: 0.97, y: 0.5)
        drainMainQueue()
        XCTAssertTrue(harness.appLauncher.launched.isEmpty)
        XCTAssertTrue(harness.hud.messages.isEmpty)

        harness.keyboardActivity.secondsSinceLastKeyDown = KeyboardActivity.typingCooldown
        doubleTapMiddle(on: coordinator, at: 1.0, x: 0.97, y: 0.5)
        drainMainQueue()
        XCTAssertEqual(harness.appLauncher.launched, [.safari])
        XCTAssertEqual(harness.hud.messages, ["Opening Safari"])
    }

    func testRecentTypingStillAllowsEdgeSlides() {
        let harness = makeHarness()
        harness.keyboardActivity.secondsSinceLastKeyDown = 0.05
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 0.02, x: 0.95, y: 0.4))
        drainMainQueue()

        XCTAssertFalse(harness.audio.setLevels.isEmpty)
        XCTAssertGreaterThan(harness.audio.level, 0.5)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
    }

    func testConfiguredTypingCooldownOverridesDefault() {
        let harness = makeHarness()
        harness.store.settings.typingTapCooldown = 0.75
        harness.keyboardActivity.secondsSinceLastKeyDown = 0.6

        doubleTapMiddle(on: harness.coordinator, at: 0.0, x: 0.97, y: 0.5)
        drainMainQueue()
        XCTAssertTrue(harness.appLauncher.launched.isEmpty)

        harness.keyboardActivity.secondsSinceLastKeyDown = 0.75
        doubleTapMiddle(on: harness.coordinator, at: 1.0, x: 0.97, y: 0.5)
        drainMainQueue()
        XCTAssertEqual(harness.appLauncher.launched, [.safari])
    }

    // MARK: - Native system HUD

    private func slideRightEdge(
        _ coordinator: AppCoordinator,
        at time: TimeInterval = 0,
        from: Double = 0.2,
        to: Double = 0.4
    ) {
        coordinator.handle(frame(at: time, x: 0.95, y: from))
        coordinator.handle(frame(at: time + 0.02, x: 0.95, y: to))
    }

    func testVolumeSlideUsesNativeSystemHUDWhenAvailable() {
        let harness = makeHarness()
        harness.systemHUD.isAvailable = true
        let coordinator = harness.coordinator

        slideRightEdge(coordinator)
        drainMainQueue()

        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertEqual(harness.mediaKeys.commands, Array(repeating: .volumeUp, count: 5))
        XCTAssertEqual(harness.mediaKeys.fineFlags, Array(repeating: false, count: 5))
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertGreaterThanOrEqual(harness.hud.dismissCount, 1)

        coordinator.handle(lift(at: 0.25))
        drainMainQueue()

        XCTAssertGreaterThan(harness.audio.refreshCount, 0)
        XCTAssertTrue(harness.hud.levels.isEmpty)
    }

    func testBrightnessSlideUsesNativeSystemHUDWhenAvailable() {
        let harness = makeHarness(systemHUD: true)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.05, y: 0.8))
        coordinator.handle(frame(at: 0.02, x: 0.05, y: 0.6))
        drainMainQueue()

        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
        XCTAssertEqual(harness.mediaKeys.commands, Array(repeating: .brightnessDown, count: 5))
        XCTAssertTrue(harness.mediaKeys.fineFlags.allSatisfy { !$0 })
        XCTAssertTrue(harness.hud.levels.isEmpty)

        coordinator.handle(lift(at: 0.25))
        drainMainQueue()

        XCTAssertGreaterThan(harness.brightness.refreshCount, 0)
        XCTAssertTrue(harness.hud.levels.isEmpty)
    }

    func testFineSlideSendsFineSystemKeys() {
        let harness = makeHarness(systemHUD: true) { store in
            store.settings.preciseSliding = true
        }
        let coordinator = harness.coordinator

        slideRightEdge(coordinator, from: 0.2, to: 0.23)
        drainMainQueue()

        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertEqual(harness.mediaKeys.commands, Array(repeating: .volumeUp, count: 3))
        XCTAssertTrue(harness.mediaKeys.fineFlags.allSatisfy { $0 })
        XCTAssertTrue(harness.hud.levels.isEmpty)
    }

    func testHiddenHUDUsesDirectLevelsWithoutNativeOrCustomHUD() {
        let harness = makeHarness(systemHUD: true) { store in
            store.settings.showHUD = false
        }
        let coordinator = harness.coordinator

        slideRightEdge(coordinator)
        drainMainQueue()

        XCTAssertFalse(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.mediaKeys.commands.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)

        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        doubleTapCorner(on: coordinator, at: 1.0, x: 0.95, y: 0.95)
        drainMainQueue()

        XCTAssertEqual(harness.audio.toggleMuteCount, 1)
        XCTAssertTrue(harness.mediaKeys.commands.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
    }

    func testCornerMuteUsesNativeMuteKeyWhenAvailable() {
        let harness = makeHarness(systemHUD: true)
        doubleTapCorner(on: harness.coordinator, at: 0.0, x: 0.95, y: 0.95)
        drainMainQueue()

        XCTAssertEqual(harness.mediaKeys.commands, [.mute])
        XCTAssertEqual(harness.mediaKeys.fineFlags, [false])
        XCTAssertEqual(harness.audio.toggleMuteCount, 0)
        XCTAssertGreaterThan(harness.audio.refreshCount, 0)
        XCTAssertGreaterThanOrEqual(harness.hud.dismissCount, 1)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testNativeKeyPostingFailureFallsBackToCustomHUD() {
        let harness = makeHarness(systemHUD: true)
        harness.mediaKeys.sendSucceeds = false
        let coordinator = harness.coordinator

        slideRightEdge(coordinator)
        drainMainQueue()

        XCTAssertEqual(harness.mediaKeys.commands, [.volumeUp])
        XCTAssertEqual(harness.audio.setLevels.count, 1)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
        XCTAssertGreaterThan(harness.audio.level, 0.5)
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()

        let attempts = harness.mediaKeys.commands.count
        slideRightEdge(coordinator, at: 1.0)
        drainMainQueue()

        XCTAssertEqual(harness.mediaKeys.commands.count, attempts, "The session stays on the fallback path")
        XCTAssertEqual(harness.audio.setLevels.count, 2)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
    }

    func testNativeMuteFailureFallsBackToDirectMute() {
        let harness = makeHarness(systemHUD: true)
        harness.mediaKeys.sendSucceeds = false
        doubleTapCorner(on: harness.coordinator, at: 0.0, x: 0.95, y: 0.95)
        drainMainQueue()

        XCTAssertEqual(harness.mediaKeys.commands, [.mute])
        XCTAssertEqual(harness.audio.toggleMuteCount, 1)
        XCTAssertTrue(harness.audio.isMuted)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
        XCTAssertEqual(harness.hud.levels.last?.muted, true)
    }

    func testCancelledNativeSlideRefreshesLevelsAndClearsStepper() {
        let harness = makeHarness(systemHUD: true, configure: pausedStore)
        let coordinator = harness.coordinator

        slideRightEdge(coordinator)
        drainMainQueue()
        let sentBefore = harness.mediaKeys.commands.count
        XCTAssertGreaterThan(sentBefore, 0)
        XCTAssertTrue(harness.audio.setLevels.isEmpty)

        coordinator.refreshPausedState(for: "com.example.paused")
        drainMainQueue()
        XCTAssertGreaterThan(harness.audio.refreshCount, 0)

        coordinator.refreshPausedState(for: "com.example.other")
        slideRightEdge(coordinator, at: 1.0)
        drainMainQueue()

        XCTAssertGreaterThan(harness.mediaKeys.commands.count, sentBefore)
        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
    }

    // MARK: - Pause and resume

    func testPauseDropsQueuedSlideEffectsEvenAfterResume() {
        let harness = makeHarness(configure: pausedStore)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 0.02, x: 0.95, y: 0.4))
        coordinator.handle(frame(at: 0.04, x: 0.95, y: 0.6))
        XCTAssertEqual(harness.freezer.beginCount, 1)

        coordinator.refreshPausedState(for: "com.example.paused")
        XCTAssertEqual(harness.freezer.endCount, 1)

        // Further frames while paused are ignored.
        coordinator.handle(frame(at: 0.06, x: 0.95, y: 0.8))

        // Resume before the main queue drains: revoked work must stay stale.
        coordinator.refreshPausedState(for: "com.example.other")
        drainMainQueue()

        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.audio.level, 0.5, accuracy: 0.0001)

        // A fresh gesture after resuming works.
        coordinator.handle(frame(at: 1.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 1.02, x: 0.95, y: 0.4))
        drainMainQueue()

        XCTAssertEqual(harness.audio.setLevels.count, 1)
        XCTAssertGreaterThan(harness.audio.level, 0.5)
        XCTAssertFalse(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
    }

    func testPauseDropsQueuedMediaCommandEvenAfterResume() {
        let harness = makeHarness(configure: pausedStore)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.8, y: 0.05))
        coordinator.handle(frame(at: 0.02, x: 0.6, y: 0.05))
        coordinator.handle(frame(at: 0.04, x: 0.4, y: 0.05))

        coordinator.refreshPausedState(for: "com.example.paused")
        coordinator.refreshPausedState(for: "com.example.other")
        drainMainQueue()

        XCTAssertTrue(harness.mediaKeys.commands.isEmpty)
        XCTAssertTrue(harness.hud.media.isEmpty)

        // A fresh swipe after resuming works.
        coordinator.handle(frame(at: 1.0, x: 0.8, y: 0.05))
        coordinator.handle(frame(at: 1.02, x: 0.6, y: 0.05))
        coordinator.handle(frame(at: 1.04, x: 0.4, y: 0.05))
        drainMainQueue()

        XCTAssertEqual(harness.mediaKeys.commands, [.next])
        XCTAssertEqual(harness.hud.media.count, 1)
        if let symbol = harness.hud.media.last {
            if case .next = symbol {
                // Expected.
            } else {
                XCTFail("expected the next-track HUD")
            }
        }
    }

    // MARK: - Scrubbing

    func testPauseCancelsActiveScrubWithoutFinalSeek() {
        let harness = makeHarness(configure: pausedStore)
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        drainMainQueue()

        let seeksBeforePause = harness.nowPlaying.seeks.count
        let scrubsBeforePause = harness.hud.scrubs.count
        XCTAssertGreaterThanOrEqual(scrubsBeforePause, 1)
        XCTAssertEqual(harness.freezer.beginCount, 1)

        // Pause while the finger is still down: reset cancels, not completes.
        coordinator.refreshPausedState(for: "com.example.paused")
        drainMainQueue()

        XCTAssertEqual(harness.freezer.endCount, 1)
        XCTAssertEqual(harness.nowPlaying.seeks.count, seeksBeforePause)
        XCTAssertEqual(harness.hud.scrubs.count, scrubsBeforePause)
        XCTAssertTrue(harness.hud.messages.isEmpty)
    }

    func testQueuedScrubEndAfterPauseIsRejected() {
        let harness = makeHarness(configure: pausedStore)
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))

        coordinator.refreshPausedState(for: "com.example.paused")
        coordinator.refreshPausedState(for: "com.example.other")
        drainMainQueue()

        XCTAssertTrue(harness.hud.scrubs.isEmpty)
        XCTAssertTrue(harness.hud.messages.isEmpty)
        XCTAssertTrue(harness.nowPlaying.seeks.isEmpty)
    }

    func testPauseDropsPendingScrubLookup() {
        let harness = makeHarness(configure: pausedStore)
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.pendingCompletions.count, 1)

        coordinator.refreshPausedState(for: "com.example.paused")
        coordinator.refreshPausedState(for: "com.example.other")
        nowPlaying.complete(with: NowPlayingController.Position(elapsed: 60, duration: 240))
        drainMainQueue()

        XCTAssertTrue(harness.hud.scrubs.isEmpty)
        XCTAssertTrue(harness.hud.messages.isEmpty)
        XCTAssertTrue(nowPlaying.seeks.isEmpty)
    }

    func testCompletedScrubShowsSeekWhenLookupReturnsLater() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.pendingCompletions.count, 1)
        XCTAssertTrue(harness.hud.scrubs.isEmpty)

        nowPlaying.complete(with: NowPlayingController.Position(elapsed: 60, duration: 240))
        drainMainQueue()

        XCTAssertEqual(harness.hud.scrubs.count, 1)
        // 0.1 of the width over the 0.75 scrub span, scaled by the default
        // 1.1× global sensitivity, maps to 26.4 s inside the 180 s window.
        XCTAssertEqual(harness.hud.scrubs.last?.position ?? -1, 86.4, accuracy: 0.001)
        XCTAssertEqual(harness.hud.scrubs.last?.duration ?? -1, 240, accuracy: 0.001)
        XCTAssertEqual(harness.hud.scrubs.last?.forward, true)
        XCTAssertEqual(nowPlaying.seeks.count, 1)
        XCTAssertEqual(nowPlaying.seeks.last ?? -1, 86.4, accuracy: 0.001)
    }

    func testScrubStartingAtTenPercentPreservesPlaybackAnchor() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        // Placing a finger on the top edge without sliding must not seek.
        coordinator.handle(frame(at: 0.0, x: 0.10, y: 0.95))
        drainMainQueue()
        XCTAssertTrue(nowPlaying.pendingCompletions.isEmpty)
        XCTAssertTrue(nowPlaying.seeks.isEmpty)
        XCTAssertTrue(harness.hud.scrubs.isEmpty)

        // Starting at 10% while playback is at 40% (96 s of 240 s).
        coordinator.handle(frame(at: 0.02, x: 0.15, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.pendingCompletions.count, 1)

        nowPlaying.complete(with: NowPlayingController.Position(elapsed: 96, duration: 240))
        drainMainQueue()

        // +5% displacement over the 0.75 scrub span, scaled by the default
        // 1.1× sensitivity, adds 13.2 s to the 96 s anchor — not 10% (24 s).
        XCTAssertEqual(harness.hud.scrubs.last?.position ?? -1, 109.2, accuracy: 0.001)
        XCTAssertEqual(nowPlaying.seeks.last ?? -1, 109.2, accuracy: 0.001)
        XCTAssertEqual(harness.hud.scrubs.last?.forward, true)
        XCTAssertFalse(nowPlaying.seeks.contains { abs($0 - 24) < 0.001 })
    }

    func testScrubMovingLeftRewindsRelativeToAnchor() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.50, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.40, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        nowPlaying.complete(with: NowPlayingController.Position(elapsed: 96, duration: 240))
        drainMainQueue()

        // -10% displacement subtracts 26.4 s from the 96 s anchor.
        XCTAssertEqual(harness.hud.scrubs.last?.position ?? -1, 69.6, accuracy: 0.001)
        XCTAssertEqual(nowPlaying.seeks.last ?? -1, 69.6, accuracy: 0.001)
        XCTAssertEqual(harness.hud.scrubs.last?.forward, false)
    }

    func testScrubStartingPositionDoesNotAffectRelativeResult() {
        let starts: [(start: Double, end: Double)] = [(0.10, 0.15), (0.60, 0.65)]
        for (start, end) in starts {
            let harness = makeHarness()
            let nowPlaying = harness.nowPlaying
            let coordinator = harness.coordinator

            coordinator.handle(frame(at: 0.0, x: start, y: 0.95))
            coordinator.handle(frame(at: 0.02, x: end, y: 0.95))
            coordinator.handle(lift(at: 0.25))
            drainMainQueue()
            nowPlaying.complete(with: NowPlayingController.Position(elapsed: 96, duration: 240))
            drainMainQueue()

            XCTAssertEqual(
                nowPlaying.seeks.last ?? -1,
                109.2,
                accuracy: 0.001,
                "A 5% slide from \(start) should seek the same amount as from 0.10"
            )
        }
    }

    func testScrubClampsToPlaybackBoundaries() {
        let cases: [(elapsed: Double, start: Double, end: Double, expected: Double)] = [
            (5, 0.50, 0.10, 0),
            (235, 0.50, 0.90, 239)
        ]
        for testCase in cases {
            let harness = makeHarness()
            let nowPlaying = harness.nowPlaying
            let coordinator = harness.coordinator

            coordinator.handle(frame(at: 0.0, x: testCase.start, y: 0.95))
            coordinator.handle(frame(at: 0.02, x: testCase.end, y: 0.95))
            coordinator.handle(lift(at: 0.25))
            drainMainQueue()
            nowPlaying.complete(
                with: NowPlayingController.Position(elapsed: testCase.elapsed, duration: 240)
            )
            drainMainQueue()

            let target = nowPlaying.seeks.last ?? -1
            XCTAssertEqual(target, testCase.expected, accuracy: 0.001)
            XCTAssertGreaterThanOrEqual(target, 0)
            XCTAssertLessThanOrEqual(target, 240)
        }
    }

    func testNewScrubUsesLatestPlaybackPosition() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator
        nowPlaying.respondsImmediately = true
        nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)

        coordinator.handle(frame(at: 0.0, x: 0.40, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.50, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.seeks.last ?? -1, 86.4, accuracy: 0.001)

        // The media has moved on since the previous gesture. The new gesture
        // must anchor to the fresh lookup and seek immediately despite the
        // previous gesture's throttle window.
        nowPlaying.response = NowPlayingController.Position(elapsed: 180, duration: 240)
        coordinator.handle(frame(at: 1.0, x: 0.40, y: 0.95))
        coordinator.handle(frame(at: 1.02, x: 0.50, y: 0.95))
        drainMainQueue()

        XCTAssertEqual(harness.hud.scrubs.last?.position ?? -1, 206.4, accuracy: 0.001)
        XCTAssertEqual(nowPlaying.seeks.last ?? -1, 206.4, accuracy: 0.001)
    }

    func testCompletedScrubShowsNothingPlayingWhenLookupReturnsNil() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.pendingCompletions.count, 1)

        nowPlaying.complete(with: nil)
        drainMainQueue()

        XCTAssertEqual(harness.hud.messages, ["Nothing playing"])
        XCTAssertTrue(harness.hud.scrubs.isEmpty)
        XCTAssertTrue(nowPlaying.seeks.isEmpty)
    }

    func testNewerSlideRejectsPendingScrubLookup() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(nowPlaying.pendingCompletions.count, 1)

        coordinator.handle(frame(at: 1.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 1.02, x: 0.95, y: 0.4))
        drainMainQueue()
        XCTAssertFalse(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)

        // The obsolete lookup says "nothing playing"; it must not replace the level HUD.
        nowPlaying.complete(with: nil)
        drainMainQueue()

        XCTAssertTrue(harness.hud.messages.isEmpty)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
        XCTAssertTrue(nowPlaying.seeks.isEmpty)
    }

    // MARK: - Haptics

    func testMediaCommandsConfirmWithHapticBuzz() {
        for command in [MediaCommand.playPause, .next, .previous] {
            let harness = makeHarness()
            harness.coordinator.slideEngine(SlideEngine(), didRecognize: command)
            drainMainQueue()

            XCTAssertEqual(harness.haptics.buzzes, [.light], "\(command) should buzz")
            XCTAssertTrue(harness.haptics.ticks.isEmpty, "\(command) should not tick")
            switch command {
            case .playPause:
                XCTAssertEqual(harness.mediaKeys.commands, [.playPause])
            case .next:
                XCTAssertEqual(harness.mediaKeys.commands, [.next])
            case .previous:
                XCTAssertEqual(harness.mediaKeys.commands, [.previous])
            }
        }
    }

    func testScrubSeeksTickAndConfirmOnFinalSeek() {
        let harness = makeHarness()
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        drainMainQueue()

        XCTAssertEqual(harness.haptics.ticks, [.light])
        XCTAssertTrue(harness.haptics.buzzes.isEmpty)
        let seeksBeforeFinal = harness.nowPlaying.seeks.count
        XCTAssertEqual(seeksBeforeFinal, 1)
        // The immediate lookup resolves the 60 s anchor, then the 10% slide
        // seeks 26.4 s forward; it must not stop at the anchor's 60 s.
        XCTAssertEqual(harness.nowPlaying.seeks.last ?? -1, 86.4, accuracy: 0.001)

        coordinator.handle(lift(at: 0.25))
        drainMainQueue()

        XCTAssertEqual(harness.nowPlaying.seeks.count, seeksBeforeFinal + 1)
        XCTAssertEqual(harness.haptics.ticks, [.light])
        XCTAssertEqual(harness.haptics.buzzes, [.light])
    }

    func testScrubWithNothingPlayingGivesNoHaptic() {
        let harness = makeHarness()
        let nowPlaying = harness.nowPlaying
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        nowPlaying.complete(with: nil)
        drainMainQueue()

        XCTAssertEqual(harness.hud.messages, ["Nothing playing"])
        XCTAssertTrue(harness.haptics.ticks.isEmpty)
        XCTAssertTrue(harness.haptics.buzzes.isEmpty)
    }

    func testHapticsUseConfiguredStrength() {
        let harness = makeHarness { store in
            store.settings.hapticStrength = .strong
        }
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        let coordinator = harness.coordinator

        coordinator.slideEngine(SlideEngine(), didRecognize: .playPause)
        drainMainQueue()
        XCTAssertEqual(harness.haptics.buzzes, [.strong])
        XCTAssertTrue(harness.haptics.ticks.isEmpty)

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        drainMainQueue()
        XCTAssertEqual(harness.haptics.ticks, [.strong])

        coordinator.handle(lift(at: 0.25))
        drainMainQueue()
        XCTAssertEqual(harness.haptics.ticks, [.strong])
        XCTAssertEqual(harness.haptics.buzzes, [.strong, .strong])
    }

    func testHapticsDisabledSuppressesActionAndScrubFeedback() {
        let harness = makeHarness { store in
            store.settings.hapticsEnabled = false
        }
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        let coordinator = harness.coordinator

        coordinator.slideEngine(SlideEngine(), didRecognizeCornerAction: .mute)
        drainMainQueue()
        XCTAssertEqual(harness.audio.toggleMuteCount, 1)

        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.5, y: 0.95))
        coordinator.handle(lift(at: 0.25))
        drainMainQueue()

        XCTAssertFalse(harness.nowPlaying.seeks.isEmpty)
        XCTAssertTrue(harness.haptics.ticks.isEmpty)
        XCTAssertTrue(harness.haptics.buzzes.isEmpty)
    }

    // MARK: - Disable

    func testDisableDropsQueuedSlideEffectsAndReleasesCursor() {
        let harness = makeHarness { store in
            store.settings.bottomEdgeEnabled = false
        }
        let coordinator = harness.coordinator

        coordinator.handle(frame(at: 0.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 0.02, x: 0.95, y: 0.4))
        coordinator.handle(frame(at: 0.04, x: 0.95, y: 0.6))
        XCTAssertEqual(harness.freezer.beginCount, 1)

        var settings = harness.store.settings
        settings.enabled = false
        harness.store.settings = settings
        coordinator.settingsDidChange()

        XCTAssertEqual(harness.freezer.endCount, 1)
        drainMainQueue()

        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)
        XCTAssertEqual(harness.freezer.beginCount, 1)
        XCTAssertEqual(harness.freezer.endCount, 1)
    }

    // MARK: - Region configuration

    func testChangingEdgeActionsRewiresLiveGestures() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        let store = harness.store

        // Both edges set to Volume: the left edge must no longer touch brightness.
        store.settings.leftEdge = .volume
        store.settings.rightEdge = .volume
        coordinator.settingsDidChange()

        coordinator.handle(frame(at: 0.0, x: 0.05, y: 0.8))
        coordinator.handle(frame(at: 0.02, x: 0.05, y: 0.6))
        drainMainQueue()

        XCTAssertFalse(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
        coordinator.handle(lift(at: 0.3))
        drainMainQueue()

        // Both edges set to Brightness: neither edge may change volume.
        store.settings.leftEdge = .brightness
        store.settings.rightEdge = .brightness
        coordinator.settingsDidChange()
        let audioCalls = harness.audio.setLevels.count

        coordinator.handle(frame(at: 1.0, x: 0.05, y: 0.8))
        coordinator.handle(frame(at: 1.02, x: 0.05, y: 0.6))
        drainMainQueue()
        XCTAssertFalse(harness.brightness.setLevels.isEmpty)
        XCTAssertEqual(harness.audio.setLevels.count, audioCalls)
        coordinator.handle(lift(at: 1.3))
        drainMainQueue()

        let brightnessCalls = harness.brightness.setLevels.count
        coordinator.handle(frame(at: 2.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 2.02, x: 0.95, y: 0.6))
        drainMainQueue()
        XCTAssertGreaterThan(harness.brightness.setLevels.count, brightnessCalls)
        XCTAssertEqual(harness.audio.setLevels.count, audioCalls)
        XCTAssertEqual(harness.hud.levels.last?.edge, .brightness)
    }

    func testDisablingEdgeRegionRewiresLiveGestures() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        let store = harness.store

        store.settings.leftEdgeEnabled = false
        coordinator.settingsDidChange()

        coordinator.handle(frame(at: 0.0, x: 0.05, y: 0.8))
        coordinator.handle(frame(at: 0.02, x: 0.05, y: 0.6))
        drainMainQueue()
        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        coordinator.handle(lift(at: 0.1))
        drainMainQueue()

        coordinator.handle(frame(at: 1.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 1.02, x: 0.95, y: 0.6))
        drainMainQueue()
        XCTAssertFalse(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
    }

    func testTopEdgeVolumeAndBottomEdgeSeekRewireLiveGestures() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        let store = harness.store

        store.settings.topEdge = .volume
        store.settings.bottomEdge = .seek
        coordinator.settingsDidChange()

        // Top edge assigned Volume: left-to-right raises the level.
        coordinator.handle(frame(at: 0.0, x: 0.4, y: 0.95))
        coordinator.handle(frame(at: 0.02, x: 0.6, y: 0.95))
        drainMainQueue()
        XCTAssertEqual(harness.hud.levels.last?.edge, .volume)
        XCTAssertGreaterThan(harness.audio.level, 0.5)
        XCTAssertTrue(harness.brightness.setLevels.isEmpty)
        coordinator.handle(lift(at: 0.3))
        drainMainQueue()

        // Bottom edge assigned Seek: moving right advances the playback anchor.
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)
        coordinator.handle(frame(at: 1.0, x: 0.4, y: 0.05))
        coordinator.handle(frame(at: 1.02, x: 0.5, y: 0.05))
        coordinator.handle(lift(at: 1.25))
        drainMainQueue()
        XCTAssertEqual(harness.nowPlaying.seeks.last ?? -1, 86.4, accuracy: 0.001)
    }

    func testSideEdgeMediaAndSeekRewireLiveGestures() {
        let harness = makeHarness()
        let coordinator = harness.coordinator
        let store = harness.store
        harness.nowPlaying.respondsImmediately = true
        harness.nowPlaying.response = NowPlayingController.Position(elapsed: 60, duration: 240)

        store.settings.leftEdge = .media
        store.settings.rightEdge = .seek
        coordinator.settingsDidChange()

        // Left edge assigned Media: swiping up skips to the next track.
        coordinator.handle(frame(at: 0.0, x: 0.05, y: 0.4))
        coordinator.handle(frame(at: 0.02, x: 0.05, y: 0.6))
        drainMainQueue()
        XCTAssertEqual(harness.mediaKeys.commands, [.next])
        XCTAssertEqual(harness.hud.media.count, 1)
        coordinator.handle(lift(at: 0.3))
        drainMainQueue()

        // Right edge assigned Seek: sliding up advances playback.
        coordinator.handle(frame(at: 1.0, x: 0.95, y: 0.4))
        coordinator.handle(frame(at: 1.02, x: 0.95, y: 0.5))
        coordinator.handle(lift(at: 1.25))
        drainMainQueue()
        XCTAssertEqual(harness.nowPlaying.seeks.last ?? -1, 86.4, accuracy: 0.001)
    }

    // MARK: - Threading

    func testPauseSerializesWithInFlightTouchFrame() {
        let harness = makeHarness(configure: pausedStore)
        let coordinator = harness.coordinator
        let freezer = harness.freezer

        let holdEntered = DispatchSemaphore(value: 0)
        let holdRelease = DispatchSemaphore(value: 0)
        freezer.onHold = {
            holdEntered.signal()
            holdRelease.wait()
        }

        coordinator.handle(frame(at: 0.0, x: 0.95, y: 0.2))
        XCTAssertEqual(freezer.beginCount, 0)

        let moveFrame = frame(at: 0.02, x: 0.95, y: 0.4)
        let frameFinished = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            coordinator.handle(moveFrame)
            frameFinished.signal()
        }
        XCTAssertEqual(holdEntered.wait(timeout: .now() + 2), .success)
        XCTAssertEqual(freezer.beginCount, 1)

        let pauseFinished = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            coordinator.refreshPausedState(for: "com.example.paused")
            pauseFinished.signal()
        }

        // The pause may not revoke the gesture while the frame holds the lock.
        XCTAssertEqual(pauseFinished.wait(timeout: .now() + 0.15), .timedOut)

        holdRelease.signal()
        XCTAssertEqual(frameFinished.wait(timeout: .now() + 2), .success)
        XCTAssertEqual(pauseFinished.wait(timeout: .now() + 2), .success)

        XCTAssertEqual(freezer.beginCount, 1)
        XCTAssertEqual(freezer.endCount, 1)

        drainMainQueue()
        XCTAssertTrue(harness.audio.setLevels.isEmpty)
        XCTAssertTrue(harness.hud.levels.isEmpty)

        // After resuming, a fresh gesture can freeze again.
        freezer.onHold = nil
        coordinator.refreshPausedState(for: "com.example.other")
        coordinator.handle(frame(at: 1.0, x: 0.95, y: 0.2))
        coordinator.handle(frame(at: 1.02, x: 0.95, y: 0.4))
        drainMainQueue()

        XCTAssertEqual(harness.audio.setLevels.count, 1)
        XCTAssertEqual(freezer.beginCount, 2)
    }

    // MARK: - Music Behavior

    private func configureMusicBehavior(
        _ store: SettingsStore,
        trigger: MusicBehaviorApp
    ) {
        store.settings.enabled = false
        store.settings.openAtLogin = false
        store.settings.musicBehaviorEnabled = true
        store.settings.musicYouTubePauseEnabled = false
        store.settings.musicAnyBrowserAudioEnabled = false
        store.settings.addMusicTriggerApp(trigger)
    }

    private func spotifySession() -> MusicSession {
        MusicSession(
            isPlaying: true,
            bundleIdentifier: "com.spotify.client",
            title: "Song",
            artist: "Artist"
        )
    }

    func testMusicBehaviorApplicationEventsRouteThroughCoordinator() {
        let trigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        let harness = makeHarness { configureMusicBehavior($0, trigger: trigger) }
        harness.musicSession.sessions = [spotifySession()]

        harness.coordinator.musicBehavior.start()
        harness.coordinator.handleApplicationDidActivate(trigger.bundleIdentifier)
        XCTAssertEqual(harness.musicSession.paused, [spotifySession()])

        harness.coordinator.handleApplicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.musicSession.resumed, [spotifySession()])
    }

    func testMusicBehaviorLaunchAndTerminateEventsRouteThroughCoordinator() {
        let trigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        let harness = makeHarness { configureMusicBehavior($0, trigger: trigger) }
        harness.musicSession.sessions = [spotifySession()]

        harness.coordinator.musicBehavior.start()
        harness.coordinator.handleApplicationDidActivate("com.apple.finder")
        harness.coordinator.handleApplicationDidLaunch(trigger.bundleIdentifier)
        XCTAssertEqual(harness.musicSession.paused, [spotifySession()])

        harness.coordinator.handleApplicationDidTerminate(trigger.bundleIdentifier)
        XCTAssertEqual(harness.musicSession.resumed, [spotifySession()])
    }

    func testCoordinatorSettingsDidChangeRoutesToMusicBehavior() {
        let trigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        let harness = makeHarness { configureMusicBehavior($0, trigger: trigger) }
        harness.musicSession.sessions = [spotifySession()]

        harness.coordinator.musicBehavior.start()
        harness.coordinator.handleApplicationDidActivate(trigger.bundleIdentifier)
        XCTAssertEqual(harness.musicSession.paused, [spotifySession()])

        harness.store.settings.musicBehaviorEnabled = false
        harness.coordinator.settingsDidChange()
        XCTAssertEqual(harness.musicSession.resumed, [spotifySession()])
    }

    func testCoordinatorStopRoutesToMusicBehavior() {
        let trigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        let harness = makeHarness { configureMusicBehavior($0, trigger: trigger) }
        harness.musicSession.sessions = [spotifySession()]

        harness.coordinator.musicBehavior.start()
        harness.coordinator.handleApplicationDidActivate(trigger.bundleIdentifier)
        XCTAssertEqual(harness.musicSession.paused, [spotifySession()])

        harness.coordinator.stop()
        XCTAssertEqual(harness.musicSession.resumed, [spotifySession()])
    }

    func testMusicBehaviorYouTubeDetectionUsesInjectedDetector() {
        let harness = makeHarness { store in
            store.settings.enabled = false
            store.settings.openAtLogin = false
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.musicSession.sessions = [
            MusicSession(
                isPlaying: true,
                bundleIdentifier: "com.apple.Safari",
                title: "Video - YouTube",
                artist: nil
            ),
            spotifySession()
        ]
        harness.youTubeDetector.status = YouTubePlaybackStatus(
            isPlaying: true,
            browserBundleIdentifier: "com.apple.Safari",
            url: "https://www.youtube.com/watch?v=abc",
            title: "Video - YouTube"
        )

        harness.coordinator.musicBehavior.start()
        XCTAssertGreaterThan(harness.youTubeDetector.fetchCount, 0)
        XCTAssertEqual(harness.musicSession.paused, [spotifySession()])

        harness.playbackActivity.setActive([])
        harness.coordinator.musicBehavior.youTubeSilenceGraceTimerFired()
        XCTAssertEqual(harness.musicSession.resumed, [spotifySession()])
    }

    func testPlayPauseTargetsActiveAppAndSkipsGlobalMediaKeyWhenHandled() {
        let harness = makeHarness()
        harness.musicSession.togglePlayPauseResult = true

        harness.coordinator.handleApplicationDidActivate("com.spotify.client")
        harness.coordinator.slideEngine(SlideEngine(), didRecognize: .playPause)
        drainMainQueue()

        XCTAssertEqual(harness.musicSession.toggledBundleIdentifiers, ["com.spotify.client"])
        XCTAssertTrue(
            harness.mediaKeys.commands.isEmpty,
            "Global media key must not fire when the active app handled play/pause"
        )
        XCTAssertEqual(harness.hud.media, [.playPause])
    }

    func testPlayPauseFallsBackToGlobalMediaKeyWhenActiveAppIsUnhandled() {
        let harness = makeHarness()
        harness.musicSession.togglePlayPauseResult = false

        harness.coordinator.handleApplicationDidActivate("com.apple.finder")
        harness.coordinator.slideEngine(SlideEngine(), didRecognize: .playPause)
        drainMainQueue()

        XCTAssertEqual(harness.musicSession.toggledBundleIdentifiers, ["com.apple.finder"])
        XCTAssertEqual(harness.mediaKeys.commands, [.playPause])
        XCTAssertEqual(harness.hud.media, [.playPause])
    }
}
