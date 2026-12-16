import AppKit
import Foundation

/// Wires the touch pipeline, the system controllers and the UI together.
public final class AppCoordinator: NSObject, StatusItemDataSource {
    private let store: SettingsStore
    private let engine = SlideEngine()
    private let monitor = TrackpadMonitor()
    private let audio = AudioController.shared
    private let brightness = BrightnessController.shared
    private let hud: HUDController
    private let freezer = CursorFreezer()

    private var statusItem: StatusItemController!
    private var settingsWindow: SettingsWindowController!

    private let snapshotLock = NSLock()
    private var snapshot = EngineConfiguration()

    private var observers: [NSObjectProtocol] = []
    private var lastTouchRefresh: TimeInterval = 0
    private var frozen = false
    private var freezeCursorEnabled = true
    private var hapticsEnabled = true
    private var hapticStrength: HapticStrength = .medium
    private var lastLoginItemPreference: Bool?




    // Top edge scrubbing (main thread only)
    /// Where the media was when the scrub started.
    private var scrubStart: NowPlayingController.Position?
    private var scrubOffset: Double = 0
    private var scrubFinished = false
    /// Bumped on every new scrub, so a late answer from an old one is ignored.
    private var scrubSession = 0
    private var lastSeekTime: TimeInterval = 0
    /// Seconds you move through when the finger crosses the whole top edge.
    private static let scrubWindowSeconds: Double = 180

    public init(store: SettingsStore = .shared) {
        self.store = store
        self.hud = HUDController(store: store)
        super.init()
    }

    // MARK: - Lifecycle

    public func start() {
        statusItem = StatusItemController(store: store, dataSource: self)
        settingsWindow = SettingsWindowController(store: store)

        engine.delegate = self
        engine.configuration = { [weak self] in self?.currentSnapshot() ?? EngineConfiguration() }
        engine.modifiers = { .current }

        monitor.onFrame = { [weak self] frame in self?.handle(frame) }
        monitor.flipVertical = store.settings.flipVerticalEdges

        observers.append(
            NotificationCenter.default.addObserver(
                forName: .slideSenseSettingsDidChange,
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

        refreshSnapshot()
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

        observers.append(
            NotificationCenter.default.addObserver(
                forName: .slideSenseCheckForUpdates,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.checkForUpdates(userInitiated: true)
            }
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.checkForUpdates(userInitiated: false)
        }

        // Media keys are the only thing that needs Accessibility, so a user who
        // turns the media strip off is never asked for it.
        promptForAccessibilityIfNeeded()

        if !store.settings.hasCompletedSetup {
            settingsWindow.show()
        }
    }

    public func stop() {
        audio.onChange = nil
        audio.stopObserving()
        statusItem?.willOpen = nil
        monitor.stop()
        engine.reset()
        freezer.end()
        observers.forEach(NotificationCenter.default.removeObserver)
        observers.removeAll()
    }

    // MARK: - Touch pipeline

    private func handle(_ frame: TouchFrame) {
        // A slide starts from the live system level. Levels are cached and kept
        // fresh by the CoreAudio/DisplayServices callbacks, but re-read once when
        // a finger lands so a change made without a notification cannot make the
        // slide jump. Nothing here runs while the pad is untouched.
        if !engine.isTrackingSlide, frame.activeContacts.count == 1,
           frame.timestamp - lastTouchRefresh > 0.25 {
            lastTouchRefresh = frame.timestamp
            brightness.refresh()
            refreshSnapshot()
        }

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
        let delays: [Double] = [1.5, 5, 15]
        for delay in delays {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.store.settings.enabled else { return }
                // Do not cut off a slide that is happening right now.
                if self.engine.isTrackingSlide { return }
                self.engine.reset()
                self.monitor.restart()
            }
        }
    }

    private func startMonitoring() {
        if !monitor.start() {
            NSLog("SlideSense: no multitouch device found — will retry when the trackpad reconnects.")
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
        new.edgeWidth = settings.edgeWidth
        new.bottomQuarterOnly = settings.bottomQuarterOnly
        new.sensitivity = settings.sensitivity
        new.currentBrightness = brightness.level
        new.currentVolume = audio.level
        new.mediaStripEnabled = settings.mediaStripEnabled
        new.mediaStripReverse = settings.mediaStripReverse
        new.quickMuteEnabled = settings.quickMuteEnabled
        new.tapToPlayEnabled = settings.tapToPlayEnabled
        new.topScrubEnabled = settings.topScrubEnabled
        new.mediaStripOneFinger = settings.mediaStripOneFinger
        new.tripleTapEnabled = settings.tripleTapPlayPause
        new.requireModifier = settings.requireModifier
        new.fineControlWithModifiers = settings.fineControlWithModifiers
        new.preciseSliding = settings.preciseSliding

        snapshotLock.lock()
        snapshot = new
        snapshotLock.unlock()

        freezeCursorEnabled = settings.freezeCursor
        hapticsEnabled = settings.hapticsEnabled
        hapticStrength = settings.hapticStrength
        monitor.flipVertical = settings.flipVerticalEdges
    }

    private func currentSnapshot() -> EngineConfiguration {
        snapshotLock.lock()
        defer { snapshotLock.unlock() }
        return snapshot
    }

    private func settingsDidChange() {
        refreshSnapshot()

        let settings = store.settings
        if settings.enabled {
            if !monitor.isRunning { startMonitoring() }
        } else {
            monitor.stop()
            engine.reset()
        }

        if settings.mediaStripEnabled {
            promptForAccessibilityIfNeeded()
        }

        if lastLoginItemPreference != settings.openAtLogin {
            lastLoginItemPreference = settings.openAtLogin
            LoginItem.sync(settings.openAtLogin)
        }

        statusItem?.refresh()
    }

    /// CoreAudio or DisplayServices reported a change (including our own).
    private var didPromptForAccessibility = false

    private func promptForAccessibilityIfNeeded() {
        guard store.settings.mediaStripEnabled, !AccessibilityPermission.isTrusted else { return }
        guard !didPromptForAccessibility else { return }
        didPromptForAccessibility = true
        AccessibilityPermission.requestIfNeeded()
    }

    private func levelsDidChange() {
        refreshSnapshot()
        statusItem?.refresh()
    }

    /// Called just before the menu is displayed, so the readouts are exact.
    private func refreshLevelsNow() {
        audio.refresh()
        brightness.refresh()
        refreshSnapshot()
        statusItem?.refresh()
    }

    // MARK: - Updates

    /// Checks GitHub releases. `userInitiated` checks report "up to date" and
    /// errors; automatic ones stay quiet unless there is something to offer.
    public func checkForUpdates(userInitiated: Bool) {
        guard !updateCheckInFlight else { return }
        guard userInitiated || store.settings.automaticallyChecksForUpdates else { return }

        if !userInitiated {
            let last = UserDefaults.standard.object(forKey: Self.lastUpdateCheckKey) as? Date ?? .distantPast
            guard Date().timeIntervalSince(last) > 24 * 3600 else { return }
        }

        updateCheckInFlight = true
        Task { @MainActor in
            defer { updateCheckInFlight = false }
            do {
                let release = try await UpdateController.shared.checkForUpdate()
                UserDefaults.standard.set(Date(), forKey: Self.lastUpdateCheckKey)

                guard let release else {
                    if userInitiated { presentUpToDateAlert() }
                    return
                }
                presentUpdateAlert(for: release)
            } catch {
                if userInitiated {
                    presentUpdateFailure(error)
                }
            }
        }
    }

    private static let lastUpdateCheckKey = "io.github.slidesense.lastUpdateCheck"
    private var updateCheckInFlight = false

    private func presentUpToDateAlert() {
        let alert = NSAlert()
        alert.messageText = "SwipePad is up to date"
        alert.informativeText = "You are running version \(SlideSenseVersion.marketing)."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentUpdateFailure(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "Could not check for updates"
        alert.informativeText = error.localizedDescription
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentUpdateAlert(for release: UpdateRelease) {
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = "SwipePad \(release.version) is available"
        alert.informativeText = "You are running \(SlideSenseVersion.marketing)."
        alert.addButton(withTitle: "Install Update")
        alert.addButton(withTitle: "Release Notes")
        alert.addButton(withTitle: "Later")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            install(release)
        case .alertSecondButtonReturn:
            NSWorkspace.shared.open(release.pageURL)
        default:
            break
        }
    }

    private func install(_ release: UpdateRelease) {
        Task { @MainActor in
            do {
                let app = try await UpdateController.shared.download(release)
                try UpdateController.shared.install(app)
                NSApp.terminate(nil)
            } catch {
                let alert = NSAlert()
                alert.alertStyle = .warning
                alert.messageText = "The update could not be installed"
                alert.informativeText = error.localizedDescription
                alert.addButton(withTitle: "OK")
                alert.addButton(withTitle: "Open Download Page")
                if alert.runModal() == .alertSecondButtonReturn {
                    NSWorkspace.shared.open(release.pageURL)
                }
            }
        }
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
        observers.append(
            NotificationCenter.default.addObserver(
                forName: .slideSenseCheckForUpdates,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                self?.checkForUpdates(userInitiated: true)
            }
        )

        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            self?.checkForUpdates(userInitiated: false)
        }

        // Media keys are the only thing that needs Accessibility, so a user who
        // turns the media strip off is never asked for it.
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
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.hud.show(edge: target, level: self.level(for: target), muted: self.audio.isMuted)
        }
    }

    public func slideEngine(_ engine: SlideEngine, didUpdateSlide target: EdgeAction, level: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch target {
            case .volume:
                self.audio.setLevel(level)
                self.hud.show(edge: .volume, level: self.audio.level, muted: self.audio.isMuted)
            case .brightness:
                self.brightness.setLevel(level)
                self.hud.show(edge: .brightness, level: self.brightness.level, muted: false)
            }
        }
    }

    public func slideEngine(_ engine: SlideEngine, didEndSlide target: EdgeAction, level: Double) {
        DispatchQueue.main.async { [weak self] in
            self?.statusItem?.refresh()
            self?.refreshSnapshot()
        }
    }

    public func slideEngine(_ engine: SlideEngine, didTick target: EdgeAction, level: Double) {
        guard hapticsEnabled else { return }
        Haptics.shared.tick(hapticStrength)
    }

    public func slideEngine(_ engine: SlideEngine, didRecognize command: MediaCommand) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch command {
            case .playPause:
                MediaKeyController.shared.send(.playPause)
                self.hud.showMedia(.playPause)
            case .next:
                MediaKeyController.shared.send(.next)
                self.hud.showMedia(.next)
            case .previous:
                MediaKeyController.shared.send(.previous)
                self.hud.showMedia(.previous)
            case .mute:
                self.audio.toggleMute()
                if self.hapticsEnabled {
                    Haptics.shared.buzz(self.hapticStrength)
                }
                self.hud.show(edge: .volume, level: self.audio.level, muted: self.audio.isMuted)
                self.statusItem?.refresh()
            }
        }
    }

    // MARK: Top edge scrubbing

    public func slideEngineDidBeginScrub(_ engine: SlideEngine) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrubSession += 1
            let session = self.scrubSession
            self.scrubStart = nil
            self.scrubOffset = 0
            self.scrubFinished = false

            // Reading the position takes a moment, so the finger may already
            // have moved (or even lifted) by the time the answer comes back.
            NowPlayingController.shared.fetchPosition { [weak self] position in
                guard let self, session == self.scrubSession, let position else { return }
                self.scrubStart = position
                self.applyScrub(final: self.scrubFinished)
            }
        }
    }

    public func slideEngine(_ engine: SlideEngine, didUpdateScrub offset: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrubOffset = offset
            self.applyScrub(final: false)
        }
    }

    public func slideEngine(_ engine: SlideEngine, didEndScrub offset: Double) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.scrubOffset = offset
            self.scrubFinished = true
            self.applyScrub(final: true)
        }
    }

    /// Shows the new time in the HUD and moves the media there.
    private func applyScrub(final: Bool) {
        guard let start = scrubStart else { return }

        // Short songs: the whole edge = the whole song. Long videos: 3 minutes.
        let window = min(start.duration, Self.scrubWindowSeconds)
        let target = min(max(start.elapsed + scrubOffset * window, 0), max(start.duration - 1, 0))

        hud.showScrub(position: target, duration: start.duration, forward: scrubOffset >= 0)

        // Seek a few times a second while sliding, and once more at the end.
        let now = ProcessInfo.processInfo.systemUptime
        if final || now - lastSeekTime > 0.2 {
            lastSeekTime = now
            NowPlayingController.shared.seek(to: target)
        }
        if final {
            scrubStart = nil
        }
    }

    private func level(for target: EdgeAction) -> Double {
        switch target {
        case .volume: return audio.level
        case .brightness: return brightness.level
        }
    }
}
