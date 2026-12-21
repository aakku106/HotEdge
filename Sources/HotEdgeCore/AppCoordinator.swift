import AppKit
import Foundation

/// Wires the touch pipeline, the system controllers and the UI together.
public final class AppCoordinator: NSObject, StatusItemDataSource {
    private let store: SettingsStore
    private let engine = SlideEngine()
    private let monitor = TrackpadMonitor()
    private let audio: any AudioControlling
    private let brightness: LevelController
    private let hud: any HUDControlling
    private let freezer: any CursorFreezing
    private let mediaKeys: any MediaKeySending
    private let nowPlaying: any NowPlayingControlling
    private let haptics: any HapticPerforming
    private let systemActions: any SystemActionPerforming
    private let appLauncher: any ApplicationLaunching
    private let musicSession: any MusicSessionControlling
    private let systemHUDAvailability: () -> Bool
    let musicBehavior: MusicBehaviorController
    private var activeBundleIdentifier: String?

    private var statusItem: StatusItemController!
    private var settingsWindow: SettingsWindowController!

    /// One synchronization boundary for engine processing, resets, cursor
    /// freezing and the configuration snapshot. Recursive so snapshot
    /// refreshes and delegate callbacks can run while `handle(_:)` holds it.
    private let stateLock = NSRecursiveLock()
    private var snapshot = EngineConfiguration()
    /// Bumped whenever a gesture starts or is revoked. Async main-thread work
    /// captures the value and drops itself when it no longer matches, so
    /// cancelled work cannot act even after gestures resume.
    private var actionGeneration: UInt64 = 0
    private var wakeReconnectGeneration: UInt64 = 0

    private var observers: [NSObjectProtocol] = []
    private var levelRefreshNeeded = true
    private var frozen = false
    /// True while gestures are paused by the frontmost app or the menu bar.
    private var paused = false
    private var pauseTimer: Timer?
    private var freezeCursorEnabled = true
    private var hapticsEnabled = true
    private var hapticStrength: HapticStrength = .medium
    private var lastLoginItemPreference: Bool?

    /// Main-thread state for a level slide replayed as system keys so macOS
    /// draws its native HUD.
    private struct SystemHUDSlide {
        let target: EdgeAction
        var stepper: SystemHUDStepper
    }
    private var systemHUDSlide: SystemHUDSlide?
    /// Set once a system key event cannot be built or posted, so the rest of
    /// the session falls back to direct writes and the custom HUD.
    private var systemHUDPostingFailed = false

    /// The native HUD is the default for volume, brightness and mute when the
    /// HUD is shown and the system lets us post the media-key events.
    private var usesSystemHUD: Bool {
        !systemHUDPostingFailed && store.settings.showHUD && systemHUDAvailability()
    }

    // Seeking/scrubbing (main thread only)
    /// Where the media was when the scrub started.
    private var scrubStart: NowPlayingController.Position?
    private var scrubOffset: Double = 0
    private var scrubFinished = false
    /// Bumped whenever a scrub starts or is superseded, so a late answer from
    /// an old lookup is ignored.
    private var scrubSession = 0
    private var lastSeekTime: TimeInterval = 0
    /// Seconds you move through when the finger crosses an edge's full span.
    private static let scrubWindowSeconds: Double = 180

    public convenience init(store: SettingsStore = .shared) {
        self.init(
            store: store,
            audio: AudioController.shared,
            brightness: BrightnessController.shared,
            hud: HUDController(store: store),
            freezer: CursorFreezer(),
            mediaKeys: MediaKeyController.shared,
            nowPlaying: NowPlayingController.shared,
            haptics: Haptics.shared,
            systemActions: SystemActionController.shared,
            appLauncher: ApplicationLaunchController.shared,
            musicSession: SystemMusicSessionController.shared,
            youTubeDetector: YouTubePlaybackDetector.shared,
            playbackActivity: AudioPlaybackActivityObserver.shared,
            keyboardActivity: .live,
            systemHUDAvailability: {
                AccessibilityPermission.isTrusted && AccessibilityPermission.canPostEvents
            }
        )
    }

    /// Designated initializer; tests inject stub system controllers.
    init(
        store: SettingsStore,
        audio: any AudioControlling,
        brightness: LevelController,
        hud: any HUDControlling,
        freezer: any CursorFreezing,
        mediaKeys: any MediaKeySending,
        nowPlaying: any NowPlayingControlling,
        haptics: any HapticPerforming,
        systemActions: any SystemActionPerforming = SystemActionController.shared,
        appLauncher: any ApplicationLaunching = ApplicationLaunchController.shared,
        musicSession: any MusicSessionControlling = SystemMusicSessionController.shared,
        youTubeDetector: any YouTubePlaybackDetecting = YouTubePlaybackDetector.shared,
        playbackActivity: any MusicPlaybackActivityObserving = AudioPlaybackActivityObserver.shared,
        keyboardActivity: KeyboardActivity = .live,
        systemHUDAvailability: @escaping () -> Bool = { false }
    ) {
        self.store = store
        self.audio = audio
        self.brightness = brightness
        self.hud = hud
        self.freezer = freezer
        self.mediaKeys = mediaKeys
        self.nowPlaying = nowPlaying
        self.haptics = haptics
        self.systemActions = systemActions
        self.appLauncher = appLauncher
        self.musicSession = musicSession
        self.systemHUDAvailability = systemHUDAvailability
        self.musicBehavior = MusicBehaviorController(
            store: store,
            mediaSession: musicSession,
            youTubeDetector: youTubeDetector,
            playbackActivity: playbackActivity
        )
        super.init()

        engine.delegate = self
        engine.configuration = { [weak self] in self?.currentSnapshot() ?? EngineConfiguration() }
        engine.modifiers = { .current }
        engine.isTyping = { [weak self] in
            guard let self else { return false }
            return keyboardActivity.isTyping(cooldown: self.store.settings.typingTapCooldown)
        }
        refreshSnapshot()
    }

    // MARK: - Lifecycle

    public func start() {
        statusItem = StatusItemController(store: store, dataSource: self)
        settingsWindow = SettingsWindowController(
            store: store,
            onQuit: { [weak self] in self?.requestQuit() }
        )

        monitor.onFrame = { [weak self] frame in self?.handle(frame) }

        observers.append(
            NotificationCenter.default.addObserver(
                forName: .hotEdgeSettingsDidChange,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.settingsDidChange()
            }
        )

        // The framework's device handle dies with sleep. After a deep sleep
        // the trackpad can take a few seconds to come back, so reconnect
        // more than once, and also when the screen wakes or the Mac unlocks.
        let wakeEvents: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
            NSWorkspace.sessionDidBecomeActiveNotification
        ]
        for event in wakeEvents {
            observers.append(
                NSWorkspace.shared.notificationCenter.addObserver(
                    forName: event,
                    object: nil,
                    queue: .main
                ) { [weak self] _ in
                    self?.reconnectTrackpadAfterWake()
                }
            )
        }

        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                let bundleIdentifier = app?.bundleIdentifier
                    ?? NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                self?.handleApplicationDidActivate(bundleIdentifier)
            }
        )

        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didLaunchApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                self?.handleApplicationDidLaunch(app?.bundleIdentifier)
            }
        )

        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                self?.handleApplicationDidTerminate(app?.bundleIdentifier)
            }
        )

        refreshSnapshot()
        refreshPausedState()
        schedulePauseExpiry()
        musicBehavior.start()
        let initialFrontmost = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        activeBundleIdentifier = initialFrontmost
        musicBehavior.applicationDidActivate(initialFrontmost)
        if store.settings.enabled {
            startMonitoring()
        }

        lastLoginItemPreference = store.settings.openAtLogin
        LoginItem.sync(store.settings.openAtLogin)

        audio.onChange = { [weak self] in self?.levelsDidChange() }
        audio.startObserving()

        statusItem.willOpen = { [weak self] in self?.refreshLevelsNow() }

        observers.append(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.settingsWindow?.refreshPermissionState()
            }
        )

        // Native HUD key presses and media keys need Accessibility, so a user
        // who has turned off every gesture that uses them is never asked.
        promptForAccessibilityIfNeeded()

        if !store.settings.hasCompletedSetup {
            settingsWindow.show()
        }
    }

    public func stop() {
        musicBehavior.stop()
        audio.onChange = nil
        audio.stopObserving()
        statusItem?.willOpen = nil
        pauseTimer?.invalidate()
        pauseTimer = nil
        monitor.stop()
        stateLock.lock()
        revokeActiveGestureLocked()
        stateLock.unlock()
        invalidateScrubFeedback()
        observers.forEach {
            NotificationCenter.default.removeObserver($0)
            NSWorkspace.shared.notificationCenter.removeObserver($0)
        }
        observers.removeAll()
    }

    // MARK: - Touch pipeline

    /// Feeds one frame from the trackpad thread. Internal so tests can drive
    /// frames without real multitouch hardware.
    func handle(_ frame: TouchFrame) {
        stateLock.lock()
        defer { stateLock.unlock() }

        let paused = snapshot.paused
        if frame.activeContacts.isEmpty {
            levelRefreshNeeded = true
        }

        // A slide starts from the live system level. Levels are cached and kept
        // fresh by the CoreAudio/DisplayServices callbacks, but re-read once
        // for each touch sequence so a change made without a notification
        // cannot make the slide jump.
        if !paused, !engine.isTrackingSlide, frame.activeContacts.count == 1,
           levelRefreshNeeded {
            levelRefreshNeeded = false
            brightness.refresh()
            refreshSnapshot()
        }

        // While paused the engine drops every frame and abandons any in-flight
        // gesture; the usual path below then releases the frozen cursor.
        engine.process(frame)

        if engine.isTrackingSlide {
            if !frozen {
                frozen = true
                if freezeCursorEnabled { freezer.begin() }
            }
            if freezeCursorEnabled { freezer.hold() }
        } else if frozen {
            frozen = false
            freezer.end()
        }
    }

    /// Restarts the trackpad monitor a few times after wake, because the
    /// trackpad is not always ready right away.
    private func reconnectTrackpadAfterWake() {
        refreshPausedState()
        schedulePauseExpiry()
        wakeReconnectGeneration &+= 1
        let generation = wakeReconnectGeneration
        let delays: [Double] = [1.5, 5, 15]
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self,
                      generation == self.wakeReconnectGeneration,
                      self.store.settings.enabled else { return }
                // Do not cut off a slide that is happening right now.
                self.stateLock.lock()
                if self.engine.isTrackingSlide {
                    self.stateLock.unlock()
                    return
                }
                self.engine.reset()
                self.stateLock.unlock()
                self.monitor.restart()
            }
        }
    }

    private func startMonitoring() {
        if !monitor.start() {
            NSLog("HotEdge: no multitouch device found — will retry when the trackpad reconnects.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                guard let self, self.store.settings.enabled, !self.monitor.isRunning else { return }
                self.startMonitoring()
            }
        }
    }

    // MARK: - Configuration

    private func refreshSnapshot() {
        let settings = store.settings
        var new = EngineConfiguration()
        new.leftEdge = settings.leftEdge
        new.rightEdge = settings.rightEdge
        new.topEdge = settings.topEdge
        new.bottomEdge = settings.bottomEdge
        new.leftEdgeEnabled = settings.leftEdgeEnabled
        new.rightEdgeEnabled = settings.rightEdgeEnabled
        new.topEdgeEnabled = settings.topEdgeEnabled
        new.bottomEdgeEnabled = settings.bottomEdgeEnabled
        new.edgeWidth = settings.edgeWidth
        new.bottomQuarterOnly = settings.bottomQuarterOnly
        new.sensitivity = settings.sensitivity
        new.currentBrightness = brightness.level
        new.currentVolume = audio.level
        new.mediaStripReverse = settings.mediaStripReverse
        new.topLeftCornerAction = settings.topLeftCornerAction
        new.topRightCornerAction = settings.topRightCornerAction
        new.bottomLeftCornerAction = settings.bottomLeftCornerAction
        new.bottomRightCornerAction = settings.bottomRightCornerAction
        new.topLeftCornerEnabled = settings.topLeftCornerEnabled
        new.topRightCornerEnabled = settings.topRightCornerEnabled
        new.bottomLeftCornerEnabled = settings.bottomLeftCornerEnabled
        new.bottomRightCornerEnabled = settings.bottomRightCornerEnabled
        new.leftMiddleApp = settings.leftMiddleApp
        new.rightMiddleApp = settings.rightMiddleApp
        new.topMiddleApp = settings.topMiddleApp
        new.bottomMiddleApp = settings.bottomMiddleApp
        new.leftMiddleEnabled = settings.leftMiddleEnabled
        new.rightMiddleEnabled = settings.rightMiddleEnabled
        new.topMiddleEnabled = settings.topMiddleEnabled
        new.bottomMiddleEnabled = settings.bottomMiddleEnabled
        new.tapToPlayEnabled = settings.tapToPlayEnabled
        new.tripleTapEnabled = settings.tripleTapPlayPause
        new.fineControlWithModifiers = settings.fineControlWithModifiers
        new.preciseSliding = settings.preciseSliding

        stateLock.lock()
        new.paused = paused
        snapshot = new
        freezeCursorEnabled = settings.freezeCursor
        hapticsEnabled = settings.hapticsEnabled
        hapticStrength = settings.hapticStrength
        stateLock.unlock()
    }

    private func currentSnapshot() -> EngineConfiguration {
        stateLock.lock()
        defer { stateLock.unlock() }
        return snapshot
    }

    private func advanceActionGeneration() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        actionGeneration &+= 1
        return actionGeneration
    }

    private func currentActionGeneration() -> UInt64 {
        stateLock.lock()
        defer { stateLock.unlock() }
        return actionGeneration
    }

    private func isCurrentAction(_ generation: UInt64) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return generation == actionGeneration
    }

    private func hapticsConfiguration() -> (enabled: Bool, strength: HapticStrength) {
        stateLock.lock()
        defer { stateLock.unlock() }
        return (hapticsEnabled, hapticStrength)
    }

    /// Haptic confirmation for discrete commands (play/pause, skips, mute).
    private func confirmActionHaptic() {
        let config = hapticsConfiguration()
        guard config.enabled else { return }
        haptics.buzz(config.strength)
    }

    /// Haptic feedback for a seek sent to the media controller: light ticks
    /// while scrubbing, a heavier buzz when the final position commits.
    private func seekHaptic(final: Bool) {
        let config = hapticsConfiguration()
        guard config.enabled else { return }
        if final {
            haptics.buzz(config.strength)
        } else {
            haptics.tick(config.strength)
        }
    }

    /// Abandons the current gesture while already holding `stateLock`.
    private func revokeActiveGestureLocked() {
        actionGeneration &+= 1
        engine.reset()
        if frozen {
            frozen = false
            freezer.end()
        }
    }

    /// Turns gestures off while the frontmost app is in the user's pause list
    /// or the menu-bar pause is active.
    func refreshPausedState(
        for bundleIdentifier: String? = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    ) {
        let settings = store.settings
        let pausedNow = settings.isPaused(bundleIdentifier: bundleIdentifier)
            || settings.isPaused(at: Date())

        stateLock.lock()
        let changed = paused != pausedNow
        paused = pausedNow
        snapshot.paused = pausedNow
        if pausedNow, changed {
            // Drop an in-flight gesture and let go of a frozen cursor while
            // serialized with touch processing; no further frames may arrive
            // if the user has lifted their finger.
            revokeActiveGestureLocked()
        }
        stateLock.unlock()

        if pausedNow, changed {
            invalidateScrubFeedback()
        }
    }

    /// Makes sure "Pause for 1 Hour" ends on time even if the menu stays closed.
    private func schedulePauseExpiry() {
        pauseTimer?.invalidate()
        pauseTimer = nil

        let settings = store.settings
        guard !settings.pausedUntilResumed, let until = settings.pausedUntil else { return }
        let remaining = until.timeIntervalSinceNow
        guard remaining > 0 else {
            // Already expired: clear it once the current settings notification
            // has finished so we do not mutate the store re-entrantly.
            DispatchQueue.main.async { [weak self] in
                self?.expireTimedPauseIfNeeded()
            }
            return
        }

        let timer = Timer(timeInterval: remaining + 0.05, repeats: false) { [weak self] _ in
            self?.expireTimedPauseIfNeeded()
        }
        RunLoop.main.add(timer, forMode: .common)
        pauseTimer = timer
    }

    private func expireTimedPauseIfNeeded() {
        var settings = store.settings
        if settings.clearExpiredPause(at: Date()) {
            store.settings = settings
        } else {
            refreshPausedState()
            schedulePauseExpiry()
            statusItem?.refresh()
        }
    }

    // MARK: - Application events

    func handleApplicationDidActivate(_ bundleIdentifier: String?) {
        activeBundleIdentifier = bundleIdentifier
        refreshPausedState(for: bundleIdentifier)
        musicBehavior.applicationDidActivate(bundleIdentifier)
    }

    func handleApplicationDidLaunch(_ bundleIdentifier: String?) {
        musicBehavior.applicationDidLaunch(bundleIdentifier)
    }

    func handleApplicationDidTerminate(_ bundleIdentifier: String?) {
        musicBehavior.applicationDidTerminate(bundleIdentifier)
    }

    func settingsDidChange() {
        refreshSnapshot()
        refreshPausedState()
        schedulePauseExpiry()
        musicBehavior.settingsDidChange()

        let settings = store.settings
        if settings.enabled {
            if !monitor.isRunning { startMonitoring() }
        } else {
            monitor.stop()
            stateLock.lock()
            revokeActiveGestureLocked()
            stateLock.unlock()
            invalidateScrubFeedback()
        }

        if settings.requiresAccessibility {
            promptForAccessibilityIfNeeded()
        }

        if lastLoginItemPreference != settings.openAtLogin {
            lastLoginItemPreference = settings.openAtLogin
            LoginItem.sync(settings.openAtLogin)
        }

        statusItem?.refresh()
    }

    private var didPromptForAccessibility = false

    private func promptForAccessibilityIfNeeded() {
        guard store.settings.requiresAccessibility, !AccessibilityPermission.isTrusted else { return }
        guard !didPromptForAccessibility else { return }
        didPromptForAccessibility = true
        AccessibilityPermission.requestIfNeeded()
    }

    private func levelsDidChange() {
        refreshSnapshot()
        statusItem?.refresh()
    }

    /// Called just before the menu is displayed, so the readouts and pause
    /// states are exact.
    private func refreshLevelsNow() {
        audio.refresh()
        brightness.refresh()
        refreshSnapshot()
        refreshPausedState()
        schedulePauseExpiry()
        statusItem?.refresh()
    }

    // MARK: - StatusItemDataSource

    public var volumeLevel: Double { audio.level }
    public var brightnessLevel: Double { brightness.level }
    public var isMuted: Bool { audio.isMuted }
    public var accessibilityGranted: Bool { AccessibilityPermission.isTrusted }

    public func requestSettings() {
        settingsWindow.show()
        settingsWindow.refreshPermissionState()
    }

    public func requestAccessibility() {
        // Native HUD key presses and media keys need Accessibility, so a user
        // who has turned off every gesture that uses them is never asked.
        promptForAccessibilityIfNeeded()
        AccessibilityPermission.openSystemSettings()
    }

    public func requestQuit() {
        NSApp.terminate(nil)
    }
}

// MARK: - SlideEngineDelegate

extension AppCoordinator: SlideEngineDelegate {
    public func slideEngine(_ engine: SlideEngine, didBeginSlide target: EdgeAction) {
        let generation = advanceActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.invalidateScrubFeedback()
            self.systemHUDSlide = nil
            if self.usesSystemHUD, target == .volume || target == .brightness {
                self.systemHUDSlide = SystemHUDSlide(
                    target: target,
                    stepper: SystemHUDStepper(start: self.level(for: target))
                )
                self.hud.dismiss()
                return
            }
            if self.store.settings.showHUD {
                self.hud.show(edge: target, level: self.level(for: target), muted: self.audio.isMuted)
            }
        }
    }

    public func slideEngine(
        _ engine: SlideEngine,
        didUpdateSlide target: EdgeAction,
        level: Double,
        fine: Bool
    ) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            if var slide = self.systemHUDSlide, slide.target == target {
                guard self.usesSystemHUD else {
                    self.systemHUDSlide = nil
                    self.applyLevelUpdate(target: target, level: level)
                    return
                }
                let presses = slide.stepper.presses(toFollow: level, fine: fine)
                self.systemHUDSlide = slide
                guard presses != 0 else { return }
                if !self.sendSystemKeys(presses, fine: fine, for: target) {
                    self.systemHUDPostingFailed = true
                    self.systemHUDSlide = nil
                    self.applyLevelUpdate(target: target, level: level)
                }
                return
            }
            self.applyLevelUpdate(target: target, level: level)
        }
    }

    public func slideEngine(_ engine: SlideEngine, didEndSlide target: EdgeAction, level: Double) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.finishSystemHUDSlide()
            self.statusItem?.refresh()
            self.refreshSnapshot()
        }
    }

    public func slideEngine(_ engine: SlideEngine, didCancelSlide target: EdgeAction) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.finishSystemHUDSlide()
            self.statusItem?.refresh()
            self.refreshSnapshot()
        }
    }

    public func slideEngine(_ engine: SlideEngine, didTick target: EdgeAction, level: Double) {
        let config = hapticsConfiguration()
        guard config.enabled else { return }
        haptics.tick(config.strength)
    }

    public func slideEngine(_ engine: SlideEngine, didRecognize command: MediaCommand) {
        let generation = advanceActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.invalidateScrubFeedback()
            switch command {
            case .playPause:
                self.toggleActivePlayPause()
                self.hud.showMedia(.playPause)
            case .next:
                self.mediaKeys.send(.next)
                self.hud.showMedia(.next)
            case .previous:
                self.mediaKeys.send(.previous)
                self.hud.showMedia(.previous)
            }
            self.confirmActionHaptic()
        }
    }

    public func slideEngine(_ engine: SlideEngine, didRecognizeCornerAction action: CornerAction) {
        let generation = advanceActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.invalidateScrubFeedback()
            switch action {
            case .mute:
                self.toggleMute()
            case .lockScreen:
                if !self.systemActions.lockScreen() {
                    self.hud.showMessage("Couldn't Lock Screen")
                }
            case .showDesktop:
                if self.systemActions.showDesktop() {
                    self.hud.showMessage("Show Desktop")
                } else {
                    self.hud.showMessage("Couldn't Show Desktop")
                }
            case .lowPowerMode:
                self.hud.showMessage("Enabling Low Power Mode…")
                self.systemActions.enableLowPowerMode { [weak self] succeeded in
                    guard let self else { return }
                    let finish = {
                        guard self.isCurrentAction(generation) else { return }
                        self.hud.showMessage(
                            succeeded ? "Low Power Mode On" : "Couldn't Enable Low Power Mode"
                        )
                    }
                    if Thread.isMainThread {
                        finish()
                    } else {
                        DispatchQueue.main.async(execute: finish)
                    }
                }
            }
            self.confirmActionHaptic()
        }
    }

    public func slideEngine(_ engine: SlideEngine, didRecognizeMiddleApp app: EdgeMiddleApp) {
        let generation = advanceActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.invalidateScrubFeedback()
            self.hud.showMessage("Opening \(app.name)")
            self.confirmActionHaptic()
            self.appLauncher.launch(app) { [weak self] succeeded in
                guard let self else { return }
                guard !succeeded else { return }
                let finish = {
                    guard self.isCurrentAction(generation) else { return }
                    self.hud.showMessage("Couldn't Open \(app.name)")
                }
                if Thread.isMainThread {
                    finish()
                } else {
                    DispatchQueue.main.async(execute: finish)
                }
            }
        }
    }

    private func toggleActivePlayPause() {
        guard let active = activeBundleIdentifier, !active.isEmpty else {
            mediaKeys.send(.playPause)
            return
        }
        musicSession.togglePlayPause(for: active) { [weak self] handled in
            guard let self, !handled else { return }
            self.mediaKeys.send(.playPause)
        }
    }

    private func toggleMute() {
        if usesSystemHUD {
            if mediaKeys.send(.mute, fine: false) {
                hud.dismiss()
                audio.refresh()
                refreshSnapshot()
                statusItem?.refresh()
                return
            }
            systemHUDPostingFailed = true
            systemHUDSlide = nil
        }
        audio.toggleMute()
        if store.settings.showHUD {
            hud.show(edge: .volume, level: audio.level, muted: audio.isMuted)
        }
        statusItem?.refresh()
    }

    // MARK: Native HUD

    /// Applies one slide update with direct system writes and the custom HUD.
    private func applyLevelUpdate(target: EdgeAction, level: Double) {
        switch target {
        case .volume:
            audio.setLevel(level)
            if store.settings.showHUD {
                hud.show(edge: .volume, level: audio.level, muted: audio.isMuted)
            }
        case .brightness:
            brightness.setLevel(level)
            if store.settings.showHUD {
                hud.show(edge: .brightness, level: brightness.level, muted: false)
            }
        case .seek, .media:
            break
        }
    }

    /// Sends volume or brightness key presses for the native HUD. Returns
    /// false when an event could not be posted so the caller can fall back.
    private func sendSystemKeys(_ count: Int, fine: Bool, for target: EdgeAction) -> Bool {
        guard count != 0 else { return true }
        let key: MediaKeyController.Command
        switch target {
        case .volume:
            key = count > 0 ? .volumeUp : .volumeDown
        case .brightness:
            key = count > 0 ? .brightnessUp : .brightnessDown
        case .seek, .media:
            return true
        }
        for _ in 0..<abs(count) {
            guard mediaKeys.send(key, fine: fine) else { return false }
        }
        return true
    }

    /// Clears a native-HUD slide and re-reads the level the system keys
    /// changed, so the menu readout and the next slide start from the truth.
    private func finishSystemHUDSlide() {
        guard let slide = systemHUDSlide else { return }
        systemHUDSlide = nil
        switch slide.target {
        case .volume: audio.refresh()
        case .brightness: brightness.refresh()
        case .seek, .media: break
        }
        refreshSnapshot()
    }

    // MARK: Seeking

    public func slideEngineDidBeginScrub(_ engine: SlideEngine) {
        let generation = advanceActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.beginScrub(generation: generation)
        }
    }

    public func slideEngine(_ engine: SlideEngine, didUpdateScrub offset: Double) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.scrubOffset = offset
            self.applyScrub(final: false)
        }
    }

    public func slideEngine(_ engine: SlideEngine, didEndScrub offset: Double) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.scrubOffset = offset
            self.scrubFinished = true
            self.applyScrub(final: true)
        }
    }

    public func slideEngineDidCancelScrub(_ engine: SlideEngine) {
        let generation = currentActionGeneration()
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isCurrentAction(generation) else { return }
            self.invalidateScrubFeedback()
        }
    }

    private func beginScrub(generation: UInt64) {
        invalidateScrubFeedback()
        let session = scrubSession

        // Reading the position takes a moment, so the finger may already
        // have moved (or even lifted) by the time the answer comes back.
        nowPlaying.fetchPosition { [weak self] position in
            guard let self,
                  session == self.scrubSession,
                  self.isCurrentAction(generation) else { return }
            guard let position else {
                self.hud.showMessage("Nothing playing")
                return
            }
            self.scrubStart = position
            self.applyScrub(final: self.scrubFinished)
        }
    }

    /// Drops any pending scrub lookup and feedback because another action or
    /// a pause superseded it.
    private func invalidateScrubFeedback() {
        finishSystemHUDSlide()
        scrubSession += 1
        scrubStart = nil
        scrubOffset = 0
        scrubFinished = false
        // A new gesture should not inherit the previous gesture's throttle.
        lastSeekTime = 0
    }

    /// Shows the new time in the HUD and moves the media there.
    private func applyScrub(final: Bool) {
        guard let start = scrubStart else { return }

        // Short songs: the whole edge = the whole song. Long videos: 3 minutes.
        let window = min(start.duration, Self.scrubWindowSeconds)
        // Anchor to where playback was when the gesture began; scrubOffset is
        // the finger's relative displacement from its initial position.
        let target = min(max(start.elapsed + scrubOffset * window, 0), max(start.duration - 1, 0))

        hud.showScrub(position: target, duration: start.duration, forward: scrubOffset >= 0)

        // Seek a few times a second once the finger has actually moved, and
        // once more at the end. Merely resolving the anchor must not seek.
        let now = ProcessInfo.processInfo.systemUptime
        if final || (scrubOffset != 0 && now - lastSeekTime > 0.2) {
            lastSeekTime = now
            nowPlaying.seek(to: target)
            seekHaptic(final: final)
        }
        if final {
            scrubStart = nil
        }
    }

    private func level(for target: EdgeAction) -> Double {
        switch target {
        case .volume: return audio.level
        case .brightness: return brightness.level
        case .seek, .media: return 0
        }
    }
}
