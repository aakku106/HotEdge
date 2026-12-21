import Foundation

/// Playback snapshot for a media session or candidate music app.
struct MusicSession: Equatable {
    var isPlaying: Bool
    var bundleIdentifier: String?
    var title: String?
    var artist: String?
}

/// Media-session surface used by `MusicBehaviorController`; tests inject a stub.
protocol MusicSessionControlling: AnyObject {
    func fetchSessions(
        candidateBundleIdentifiers: [String],
        completion: @escaping ([MusicSession]) -> Void
    )
    func pause(_ session: MusicSession, completion: @escaping (Bool) -> Void)
    func resume(_ session: MusicSession, completion: @escaping (Bool) -> Void)
    /// Toggles play/pause for a specific app (e.g. the active app on a
    /// three-finger tap). Returns false when the app has no controllable media
    /// session so callers can fall back to a global media key.
    func togglePlayPause(for bundleIdentifier: String, completion: @escaping (Bool) -> Void)
}

extension MusicSessionControlling {
    func togglePlayPause(for bundleIdentifier: String, completion: @escaping (Bool) -> Void) {
        completion(false)
    }
}

/// Result of polling supported browsers for an actively playing YouTube video.
struct YouTubePlaybackStatus: Equatable {
    var isPlaying: Bool
    var browserBundleIdentifier: String?
    var url: String?
    var title: String?
}

/// Browser/YouTube surface used by `MusicBehaviorController`; tests inject a stub.
protocol YouTubePlaybackDetecting: AnyObject {
    /// Periodic polling entry point used by the legacy fallback on systems
    /// without CoreAudio process observation.
    func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void)
    /// One-shot full check used when browser audio starts/ends or music
    /// starts, so event-driven monitoring never needs a polling timer.
    func fetchStatusNow(_ completion: @escaping (YouTubePlaybackStatus?) -> Void)
    /// Clears cached polling state (called when YouTube detection stops).
    func reset()
}

extension YouTubePlaybackDetecting {
    func fetchStatusNow(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
        reset()
        fetchStatus(completion)
    }

    func reset() {}
}

/// Audio-output activity surface used by `MusicBehaviorController`; tests
/// inject a stub. The production observer is event-driven and has no polling.
protocol MusicPlaybackActivityObserving: AnyObject {
    var onChange: (() -> Void)? { get set }
    /// False when the OS has no CoreAudio process-object support. The
    /// controller falls back to periodic polling in that case.
    var isSupported: Bool { get }
    /// Bundle identifiers of processes currently producing audio output.
    var activeBundleIdentifiers: Set<String> { get }
    func startObserving()
    func stopObserving()
}

/// Automatically pauses background music while browser playback (YouTube or
/// any supported browser audio) or a selected app is triggering, then resumes
/// only the music it paused itself.
///
/// All methods are expected on the main thread. Asynchronous callbacks from
/// the injected system adapters also arrive on the main thread.
final class MusicBehaviorController {
    private let store: SettingsStore
    private let mediaSession: any MusicSessionControlling
    private let youTubeDetector: any YouTubePlaybackDetecting
    private let playbackActivity: any MusicPlaybackActivityObserving
    private let pollInterval: TimeInterval

    /// How long browser audio must stay silent before the browser trigger is
    /// considered over. Covers short gaps between videos/ads and avoids
    /// resuming music for a momentary blip.
    private static let browserSilenceGrace: TimeInterval = 2.0
    /// Delays for re-checking after a browser audio start when Now Playing or
    /// the page has not caught up yet.
    private static let youTubeCheckRetryDelays: [TimeInterval] = [1.5, 3.0]

    private var timer: Timer?
    private var running = false
    /// Legacy fallback only: whether periodic YouTube polling is active on
    /// systems without CoreAudio process observation.
    private var youTubeMonitoringActive = false
    /// One-shot YouTube detection scheduling used with event-driven playback
    /// observation (no repeating timer).
    private var youTubeCheckTimer: Timer?
    private var silenceGraceTimer: Timer?
    private var anyBrowserSilenceTimer: Timer?
    private var anyBrowserTriggerActive = false
    private var anyBrowserTriggerBundleIdentifiers: Set<String> = []
    private var youTubeCheckInFlight = false
    private var youTubeCheckAttempts = 0
    private var lastBrowserAudioActive = false
    private var lastMusicAudioActive = false

    // Application triggers
    private var frontmostBundleIdentifier: String?
    /// Selected apps explicitly launched by the launch notification. Cleared
    /// when another app becomes active or the app terminates.
    private var launchedTriggerApplications: Set<String> = []

    // YouTube trigger
    private var youTubeStatus: YouTubePlaybackStatus?
    private var youTubeActive = false

    // Media sessions / pause ownership
    private var latestSessions: [MusicSession] = []
    private var pausedSession: MusicSession?
    private var userOverrodePause = false

    // Trigger episode state
    private var episodeActive = false
    private var episodeEvaluated = false
    /// Trigger apps/browsers that were active during the current episode.
    /// Kept after the trigger ends so a stale snapshot of the trigger app
    /// playing media cannot block resuming the music HotEdge paused.
    private var episodeTriggerBundleIdentifiers: Set<String> = []
    private var sessionRequestToken: UInt64 = 0
    private var youTubeFetchToken: UInt64 = 0

    // Pause request ordering
    private var pauseToken: UInt64 = 0
    private var pauseInFlight = false
    private var resumeAfterPauseCompletes = false

    init(
        store: SettingsStore,
        mediaSession: any MusicSessionControlling,
        youTubeDetector: any YouTubePlaybackDetecting,
        playbackActivity: any MusicPlaybackActivityObserving = AudioPlaybackActivityObserver.shared,
        pollInterval: TimeInterval = 1.5
    ) {
        self.store = store
        self.mediaSession = mediaSession
        self.youTubeDetector = youTubeDetector
        self.playbackActivity = playbackActivity
        self.pollInterval = pollInterval
    }

    deinit {
        timer?.invalidate()
        youTubeCheckTimer?.invalidate()
        silenceGraceTimer?.invalidate()
        anyBrowserSilenceTimer?.invalidate()
        playbackActivity.onChange = nil
        playbackActivity.stopObserving()
    }

    // MARK: - Lifecycle

    func start() {
        guard !running else { return }
        running = true
        playbackActivity.onChange = { [weak self] in
            self?.playbackActivityDidChange()
        }
        playbackActivity.startObserving()
        _ = refreshPlaybackActivityFlags()
        if playbackActivity.isSupported {
            if usesAnyBrowserAudioTrigger {
                let activated = syncAnyBrowserTrigger(
                    with: playbackActivity.activeBundleIdentifiers,
                    scheduleGraceWhenSilent: false
                )
                if activated,
                   hasPlayingBackgroundMusicAudio || pausedSession != nil || pauseInFlight {
                    evaluate()
                }
            } else if shouldCheckYouTube {
                beginYouTubeDetection()
            }
        } else {
            syncPlaybackMonitoring()
        }
        updateTimer()
    }

    func stop() {
        guard running else { return }
        running = false
        timer?.invalidate()
        timer = nil
        playbackActivity.onChange = nil
        playbackActivity.stopObserving()
        sessionRequestToken &+= 1
        clearYouTubeState(resetDetector: true)
        clearAnyBrowserTriggerState()
        lastBrowserAudioActive = false
        lastMusicAudioActive = false
        launchedTriggerApplications.removeAll()

        episodeActive = false
        episodeEvaluated = false
        if pauseInFlight {
            let shouldResume = pausedSession != nil && !userOverrodePause
            resumeAfterPauseCompletes = shouldResume
            if !shouldResume {
                clearPausedState()
            } else {
                userOverrodePause = false
            }
        } else {
            resumeOwnedSession()
            clearEpisodeState()
        }
        latestSessions = []
    }

    // MARK: - Events

    func settingsDidChange() {
        let settings = store.settings

        launchedTriggerApplications = launchedTriggerApplications.filter {
            settings.isMusicTriggerApp(bundleIdentifier: $0)
        }
        let anyBrowserMode = playbackActivity.isSupported && settings.musicAnyBrowserAudioEnabled
        if !settings.musicBehaviorEnabled
            || (!anyBrowserMode && !settings.musicYouTubePauseEnabled) {
            clearYouTubeState(resetDetector: true)
            clearAnyBrowserTriggerState()
        } else if anyBrowserMode {
            clearYouTubeState(resetDetector: true)
        } else {
            clearAnyBrowserTriggerState()
        }
        if !settings.musicBehaviorEnabled {
            sessionRequestToken &+= 1
        }

        // If the paused source was removed from the allowed sources, stop
        // owning it and let it play again before evaluating the new settings.
        if let paused = pausedSession,
           !pauseInFlight,
           !settings.isMusicSourceEligible(bundleIdentifier: paused.bundleIdentifier) {
            resumeOwnedSession()
        }

        if anyBrowserMode, settings.musicBehaviorEnabled {
            _ = syncAnyBrowserTrigger(
                with: playbackActivity.activeBundleIdentifiers,
                scheduleGraceWhenSilent: false
            )
        }
        evaluate()
        if playbackActivity.isSupported {
            _ = refreshPlaybackActivityFlags()
            if shouldCheckYouTube {
                beginYouTubeDetection()
            }
        }
    }

    func applicationDidActivate(_ bundleIdentifier: String?) {
        frontmostBundleIdentifier = bundleIdentifier
        launchedTriggerApplications.removeAll()
        evaluate()
        if playbackActivity.isSupported,
           let bundleIdentifier,
           Self.isBrowserAudioBundle(bundleIdentifier),
           hasAnyBrowserAudio {
            beginYouTubeDetection()
        }
    }

    func applicationDidLaunch(_ bundleIdentifier: String?) {
        guard let bundleIdentifier,
              store.settings.isMusicTriggerApp(bundleIdentifier: bundleIdentifier) else { return }
        launchedTriggerApplications.insert(bundleIdentifier)
        evaluate()
    }

    func applicationDidTerminate(_ bundleIdentifier: String?) {
        guard let bundleIdentifier else { return }
        launchedTriggerApplications.remove(bundleIdentifier)
        if frontmostBundleIdentifier == bundleIdentifier {
            frontmostBundleIdentifier = nil
        }
        if playbackActivity.isSupported,
           youTubeTriggerActive,
           youTubeStatus?.browserBundleIdentifier == bundleIdentifier {
            // The browser playing YouTube is gone; no need to wait for the
            // audio observer or silence grace period.
            clearYouTubeState(resetDetector: true)
        }
        evaluate()
    }

    /// Polls the media session and, on the legacy fallback path, the YouTube
    /// detector. Exposed internally so tests can drive a tick without waiting
    /// on a timer.
    func poll() {
        guard running, store.settings.musicBehaviorEnabled else { return }

        if shouldMonitorYouTube {
            let token = youTubeFetchToken
            youTubeDetector.fetchStatus { [weak self] status in
                guard let self,
                      token == self.youTubeFetchToken,
                      self.running,
                      self.store.settings.musicBehaviorEnabled,
                      self.store.settings.musicYouTubePauseEnabled else { return }
                self.handleYouTubeStatus(status)
            }
        }

        let needsSession = (episodeActive && !episodeEvaluated)
            || pausedSession != nil
            || pauseInFlight
        if needsSession {
            requestSessionFetch()
        }
    }

    // MARK: - Background playback gate

    /// Legacy fallback only: systems without CoreAudio process objects keep the
    /// previous periodic polling behavior.
    private var shouldMonitorYouTube: Bool {
        guard running,
              !playbackActivity.isSupported,
              store.settings.musicBehaviorEnabled,
              store.settings.musicYouTubePauseEnabled else {
            return false
        }
        return true
    }

    private var youTubeEnabled: Bool {
        running
            && store.settings.musicBehaviorEnabled
            && store.settings.musicYouTubePauseEnabled
    }

    /// Whether event-driven, any-browser audio triggers are selected. On
    /// systems without CoreAudio process observation this stays false so the
    /// legacy YouTube polling fallback keeps working.
    private var usesAnyBrowserAudioTrigger: Bool {
        running
            && store.settings.musicBehaviorEnabled
            && store.settings.musicAnyBrowserAudioEnabled
            && playbackActivity.isSupported
    }

    private var browserTriggerActive: Bool {
        guard running, store.settings.musicBehaviorEnabled else { return false }
        if usesAnyBrowserAudioTrigger {
            return anyBrowserTriggerActive
        }
        guard store.settings.musicYouTubePauseEnabled else { return false }
        return youTubeActive && youTubeStatus?.isPlaying == true
    }

    private var hasAnyBrowserAudio: Bool {
        playbackActivity.activeBundleIdentifiers.contains(where: Self.isBrowserAudioBundle)
    }

    private var hasPlayingBackgroundMusicAudio: Bool {
        let active = playbackActivity.activeBundleIdentifiers
        guard !active.isEmpty else { return false }
        return active.contains(where: isBackgroundMusicAudioBundle)
    }

    private func isBackgroundMusicAudioBundle(_ bundleIdentifier: String) -> Bool {
        guard !bundleIdentifier.isEmpty else { return false }
        if Self.isBrowserAudioBundle(bundleIdentifier) {
            return false
        }
        return store.settings.isMusicSourceEligible(bundleIdentifier: bundleIdentifier)
    }

    private static func isBrowserAudioBundle(_ bundleIdentifier: String) -> Bool {
        if bundleIdentifier.hasPrefix("com.apple.WebKit") {
            return true
        }
        return YouTubePlaybackDetector.supportedBrowsers.contains { browser in
            bundleIdentifier == browser.bundleIdentifier
                || bundleIdentifier.hasPrefix(browser.bundleIdentifier + ".")
        }
    }

    /// Whether an event-driven one-shot YouTube check is currently warranted:
    /// browser audio is playing and there is background music to pause (or an
    /// owned trigger is holding it paused).
    private var shouldCheckYouTube: Bool {
        guard youTubeEnabled,
              !usesAnyBrowserAudioTrigger,
              playbackActivity.isSupported,
              !youTubeTriggerActive else { return false }
        guard hasAnyBrowserAudio else { return false }
        return hasPlayingBackgroundMusicAudio || pausedSession != nil || pauseInFlight
    }

    /// Updates the cached browser/music audio activity flags and reports which
    /// kind just started. Used to turn CoreAudio state changes into one-shot
    /// checks instead of periodic polling.
    @discardableResult
    private func refreshPlaybackActivityFlags() -> (browserStarted: Bool, musicStarted: Bool) {
        let active = playbackActivity.activeBundleIdentifiers
        let browserActive = active.contains(where: Self.isBrowserAudioBundle)
        let musicActive = active.contains(where: isBackgroundMusicAudioBundle)
        let browserStarted = browserActive && !lastBrowserAudioActive
        let musicStarted = musicActive && !lastMusicAudioActive
        lastBrowserAudioActive = browserActive
        lastMusicAudioActive = musicActive
        return (browserStarted, musicStarted)
    }

    private func playbackActivityDidChange() {
        guard running else { return }
        let transitions = refreshPlaybackActivityFlags()
        guard playbackActivity.isSupported else {
            syncPlaybackMonitoring()
            return
        }

        let active = playbackActivity.activeBundleIdentifiers
        let anyBrowserTriggerJustActivated = usesAnyBrowserAudioTrigger
            ? syncAnyBrowserTrigger(with: active, scheduleGraceWhenSilent: true)
            : false

        if pausedSession != nil,
           !pauseInFlight,
           active.contains(where: isPotentialManualResumeAudio) {
            // The user resumed the paused music or started another eligible
            // source; refresh sessions so ownership is released promptly.
            requestSessionFetch()
        }

        if effectiveTriggerActive,
           transitions.musicStarted,
           pausedSession == nil,
           !pauseInFlight,
           !userOverrodePause,
           episodeActive,
           episodeEvaluated {
            // Music started while a trigger (YouTube or an app trigger) is
            // already active, e.g. after YouTube began with no music playing.
            episodeEvaluated = false
            requestSessionFetch()
        }

        if usesAnyBrowserAudioTrigger {
            if anyBrowserTriggerJustActivated {
                if hasPlayingBackgroundMusicAudio || pausedSession != nil || pauseInFlight {
                    evaluate()
                }
            } else if effectiveTriggerActive,
                      transitions.musicStarted,
                      !episodeActive {
                evaluate()
            }
        } else if youTubeTriggerActive {
            updateYouTubeBrowserAudioState()
        } else if shouldCheckYouTube {
            if transitions.browserStarted || transitions.musicStarted {
                beginYouTubeDetection()
            }
        } else {
            cancelInactiveYouTubeDetection()
        }

        updateTimer()
    }

    private func isPotentialManualResumeAudio(_ bundleIdentifier: String) -> Bool {
        guard let paused = pausedSession else { return false }
        if bundleIdentifier == paused.bundleIdentifier {
            return true
        }
        guard !Self.isBrowserAudioBundle(bundleIdentifier) else { return false }
        return store.settings.isMusicSourceEligible(bundleIdentifier: bundleIdentifier)
    }

    private func isBrowserAudioActive(for browserBundleIdentifier: String?) -> Bool {
        let active = playbackActivity.activeBundleIdentifiers
        guard let browser = browserBundleIdentifier, !browser.isEmpty else {
            return active.contains(where: Self.isBrowserAudioBundle)
        }
        if active.contains(where: { bundle in
            bundle == browser || bundle.hasPrefix(browser + ".")
        }) {
            return true
        }
        // Safari renders web media in WebKit helper processes.
        if browser == "com.apple.Safari",
           active.contains(where: { $0.hasPrefix("com.apple.WebKit") }) {
            return true
        }
        return false
    }

    // MARK: - Any-browser trigger

    /// Maps CoreAudio process bundle identifiers to the browser bundle
    /// identifiers used by media sessions, e.g. Safari's WebKit helper to
    /// `com.apple.Safari` and Chromium helper processes to their browser.
    private func browserTriggerIdentifiers(for active: Set<String>) -> Set<String> {
        var identifiers = Set<String>()
        for bundleIdentifier in active where Self.isBrowserAudioBundle(bundleIdentifier) {
            identifiers.insert(bundleIdentifier)
            if bundleIdentifier.hasPrefix("com.apple.WebKit") {
                identifiers.insert("com.apple.Safari")
            }
            if let browser = YouTubePlaybackDetector.supportedBrowsers.first(where: {
                bundleIdentifier == $0.bundleIdentifier
                    || bundleIdentifier.hasPrefix($0.bundleIdentifier + ".")
            }) {
                identifiers.insert(browser.bundleIdentifier)
            }
        }
        return identifiers
    }

    /// Updates the any-browser trigger from CoreAudio activity. Returns true
    /// when the trigger transitioned from inactive to active.
    @discardableResult
    private func syncAnyBrowserTrigger(
        with active: Set<String>,
        scheduleGraceWhenSilent: Bool
    ) -> Bool {
        guard usesAnyBrowserAudioTrigger else { return false }
        let browserIdentifiers = browserTriggerIdentifiers(for: active)
        if !browserIdentifiers.isEmpty {
            anyBrowserSilenceTimer?.invalidate()
            anyBrowserSilenceTimer = nil
            anyBrowserTriggerBundleIdentifiers.formUnion(browserIdentifiers)
            if !anyBrowserTriggerActive {
                anyBrowserTriggerActive = true
                return true
            }
            return false
        }
        if anyBrowserTriggerActive, scheduleGraceWhenSilent {
            scheduleAnyBrowserSilenceTimer()
        }
        return false
    }

    private func scheduleAnyBrowserSilenceTimer() {
        guard anyBrowserSilenceTimer == nil else { return }
        let timer = Timer(timeInterval: Self.browserSilenceGrace, repeats: false) { [weak self] _ in
            self?.anyBrowserSilenceGraceTimerFired()
        }
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        anyBrowserSilenceTimer = timer
    }

    /// Exposed internally so tests can expire the browser silence grace period
    /// without waiting on the timer.
    func anyBrowserSilenceGraceTimerFired() {
        anyBrowserSilenceTimer?.invalidate()
        anyBrowserSilenceTimer = nil
        guard running, usesAnyBrowserAudioTrigger, anyBrowserTriggerActive else { return }
        let browserIdentifiers = browserTriggerIdentifiers(
            for: playbackActivity.activeBundleIdentifiers
        )
        if !browserIdentifiers.isEmpty {
            anyBrowserTriggerBundleIdentifiers.formUnion(browserIdentifiers)
            return
        }
        anyBrowserTriggerActive = false
        anyBrowserTriggerBundleIdentifiers.removeAll()
        evaluate()
    }

    private func clearAnyBrowserTriggerState() {
        anyBrowserSilenceTimer?.invalidate()
        anyBrowserSilenceTimer = nil
        anyBrowserTriggerActive = false
        anyBrowserTriggerBundleIdentifiers.removeAll()
    }

    // MARK: - YouTube trigger

    private func beginYouTubeDetection() {
        guard shouldCheckYouTube else { return }
        guard !youTubeCheckInFlight, youTubeCheckTimer == nil else { return }
        youTubeCheckAttempts = 0
        runYouTubeCheck()
    }

    private func runYouTubeCheck() {
        guard shouldCheckYouTube else { return }
        cancelYouTubeCheckTimer()
        guard !youTubeCheckInFlight else { return }
        youTubeCheckInFlight = true
        youTubeFetchToken &+= 1
        let token = youTubeFetchToken
        youTubeDetector.fetchStatusNow { [weak self] status in
            guard let self, token == self.youTubeFetchToken else { return }
            self.youTubeCheckInFlight = false
            guard self.youTubeEnabled, self.playbackActivity.isSupported else { return }
            if let status, status.isPlaying {
                self.youTubeCheckAttempts = 0
                self.handleYouTubeStatus(status)
                return
            }
            guard self.shouldCheckYouTube else { return }
            self.scheduleYouTubeRetry()
        }
    }

    private func scheduleYouTubeRetry() {
        guard shouldCheckYouTube else { return }
        guard youTubeCheckAttempts < Self.youTubeCheckRetryDelays.count else { return }
        let delay = Self.youTubeCheckRetryDelays[youTubeCheckAttempts]
        youTubeCheckAttempts += 1
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            self?.youTubeCheckTimerFired()
        }
        timer.tolerance = min(0.5, delay * 0.2)
        RunLoop.main.add(timer, forMode: .common)
        youTubeCheckTimer = timer
    }

    /// Exposed internally so tests can fire the scheduled check without waiting.
    func youTubeCheckTimerFired() {
        youTubeCheckTimer?.invalidate()
        youTubeCheckTimer = nil
        guard shouldCheckYouTube else {
            cancelInactiveYouTubeDetection()
            return
        }
        runYouTubeCheck()
    }

    private func updateYouTubeBrowserAudioState() {
        guard playbackActivity.isSupported, youTubeTriggerActive else {
            cancelSilenceGraceTimer()
            return
        }
        if isBrowserAudioActive(for: youTubeStatus?.browserBundleIdentifier) {
            cancelSilenceGraceTimer()
            return
        }
        guard silenceGraceTimer == nil else { return }
        let timer = Timer(timeInterval: Self.browserSilenceGrace, repeats: false) { [weak self] _ in
            self?.youTubeSilenceGraceTimerFired()
        }
        timer.tolerance = 0.25
        RunLoop.main.add(timer, forMode: .common)
        silenceGraceTimer = timer
    }

    /// Exposed internally so tests can expire the silence grace period without
    /// waiting on the timer.
    func youTubeSilenceGraceTimerFired() {
        silenceGraceTimer?.invalidate()
        silenceGraceTimer = nil
        guard running, playbackActivity.isSupported, youTubeTriggerActive else { return }
        guard !isBrowserAudioActive(for: youTubeStatus?.browserBundleIdentifier) else { return }
        guard hasAnyBrowserAudio else {
            finishYouTubeTrigger()
            return
        }
        // Another browser is still producing audio; confirm whether YouTube
        // moved there before resuming music.
        runYouTubeHandoffCheck()
    }

    private func runYouTubeHandoffCheck() {
        guard youTubeTriggerActive else { return }
        guard !youTubeCheckInFlight else {
            updateYouTubeBrowserAudioState()
            return
        }
        youTubeCheckInFlight = true
        youTubeFetchToken &+= 1
        let token = youTubeFetchToken
        youTubeDetector.fetchStatusNow { [weak self] status in
            guard let self, token == self.youTubeFetchToken else { return }
            self.youTubeCheckInFlight = false
            guard self.running, self.playbackActivity.isSupported, self.youTubeTriggerActive else { return }
            if let status, status.isPlaying {
                self.handleYouTubeStatus(status)
            } else {
                self.finishYouTubeTrigger()
            }
        }
    }

    private func finishYouTubeTrigger() {
        guard running else { return }
        clearYouTubeState(resetDetector: true)
        evaluate()
    }

    private func cancelInactiveYouTubeDetection() {
        guard !youTubeTriggerActive else { return }
        let hasPendingWork = youTubeCheckTimer != nil
            || youTubeCheckInFlight
            || youTubeStatus != nil
            || youTubeActive
        guard hasPendingWork else { return }
        clearYouTubeState(resetDetector: true)
        evaluate()
    }

    private func syncPlaybackMonitoring() {
        guard running else {
            updateTimer()
            return
        }

        guard !playbackActivity.isSupported else {
            updateTimer()
            return
        }

        let shouldMonitor = shouldMonitorYouTube
        guard shouldMonitor != youTubeMonitoringActive else {
            updateTimer()
            return
        }

        youTubeMonitoringActive = shouldMonitor
        if shouldMonitor {
            updateTimer()
            poll()
        } else {
            clearYouTubeState(resetDetector: true)
            evaluate()
        }
    }

    private func clearYouTubeState(resetDetector: Bool) {
        youTubeMonitoringActive = false
        youTubeFetchToken &+= 1
        youTubeCheckInFlight = false
        youTubeCheckAttempts = 0
        cancelYouTubeCheckTimer()
        cancelSilenceGraceTimer()
        youTubeStatus = nil
        youTubeActive = false
        if resetDetector {
            youTubeDetector.reset()
        }
    }

    private func cancelYouTubeCheckTimer() {
        youTubeCheckTimer?.invalidate()
        youTubeCheckTimer = nil
    }

    private func cancelSilenceGraceTimer() {
        silenceGraceTimer?.invalidate()
        silenceGraceTimer = nil
    }

    // MARK: - Trigger evaluation

    private var effectiveTriggerActive: Bool {
        guard running, store.settings.musicBehaviorEnabled else { return false }
        if browserTriggerActive { return true }
        return applicationTriggerActive
    }

    private var youTubeTriggerActive: Bool {
        guard !usesAnyBrowserAudioTrigger,
              store.settings.musicBehaviorEnabled,
              store.settings.musicYouTubePauseEnabled else { return false }
        return youTubeActive && youTubeStatus?.isPlaying == true
    }

    private var applicationTriggerActive: Bool {
        let settings = store.settings
        guard settings.musicBehaviorEnabled,
              settings.musicTriggerAppsEnabled else { return false }
        if settings.isMusicTriggerApp(bundleIdentifier: frontmostBundleIdentifier) {
            return true
        }
        return launchedTriggerApplications.contains {
            settings.isMusicTriggerApp(bundleIdentifier: $0)
        }
    }

    private func evaluate() {
        guard running else { return }
        let active = effectiveTriggerActive

        if active {
            if !episodeActive {
                episodeActive = true
                userOverrodePause = false
                episodeTriggerBundleIdentifiers = triggeringBundleIdentifiers()
                if pauseInFlight || pausedSession != nil {
                    // A pause from the previous episode is still settling;
                    // keep ownership rather than starting a second pause.
                    episodeEvaluated = true
                    resumeAfterPauseCompletes = false
                } else {
                    episodeEvaluated = false
                    requestSessionFetch()
                }
            } else if !episodeEvaluated {
                episodeTriggerBundleIdentifiers.formUnion(triggeringBundleIdentifiers())
                requestSessionFetch()
            } else if pausedSession != nil, !pauseInFlight {
                checkManualOverride()
            }
        } else if episodeActive || pausedSession != nil || pauseInFlight {
            endTriggerEpisode()
        }

        syncPlaybackMonitoring()
    }

    private func handleSessions(_ sessions: [MusicSession]) {
        defer { syncPlaybackMonitoring() }
        latestSessions = sessions

        guard effectiveTriggerActive else { return }

        if !episodeActive {
            return
        }

        if !episodeEvaluated {
            episodeEvaluated = true
            guard let session = sessions.first(where: isEligibleMusicSession) else {
                // No playing eligible source (or an unavailable session): leave
                // music alone for this episode.
                return
            }
            issuePause(session)
            return
        }

        if pausedSession != nil, !pauseInFlight {
            checkManualOverride()
        }
    }

    private func handleYouTubeStatus(_ status: YouTubePlaybackStatus?) {
        youTubeStatus = status
        youTubeActive = status?.isPlaying == true
        if youTubeActive {
            cancelSilenceGraceTimer()
        }
        evaluate()
        updateYouTubeBrowserAudioState()
    }

    private var candidateBundleIdentifiers: [String] {
        let settings = store.settings
        switch settings.musicSourceMode {
        case .selected:
            return settings.musicSourceApps.map(\.bundleIdentifier)
        case .anyDetected:
            return [
                MusicBehaviorApp.spotify.bundleIdentifier,
                MusicBehaviorApp.music.bundleIdentifier
            ]
        }
    }

    private func requestSessionFetch() {
        sessionRequestToken &+= 1
        let token = sessionRequestToken
        mediaSession.fetchSessions(
            candidateBundleIdentifiers: candidateBundleIdentifiers
        ) { [weak self] sessions in
            guard let self, token == self.sessionRequestToken else { return }
            self.handleSessions(sessions)
        }
    }

    // MARK: - Pausing and resuming

    private func issuePause(_ session: MusicSession) {
        guard !pauseInFlight else { return }
        pauseToken &+= 1
        let token = pauseToken
        pauseInFlight = true
        resumeAfterPauseCompletes = false
        pausedSession = session
        // Avoid treating the pre-pause snapshot as a manual resume on the next
        // evaluation; the next real poll or command completion updates this.
        latestSessions = latestSessions.map { current in
            guard current.isPlaying,
                  current.bundleIdentifier == session.bundleIdentifier else {
                return current
            }
            var updated = current
            updated.isPlaying = false
            return updated
        }

        mediaSession.pause(session) { [weak self] succeeded in
            guard let self, token == self.pauseToken else { return }
            self.pauseInFlight = false
            if succeeded {
                if self.resumeAfterPauseCompletes || !self.effectiveTriggerActive {
                    self.resumeAfterPauseCompletes = false
                    self.resumeOwnedSession()
                }
            } else {
                self.resumeAfterPauseCompletes = false
                if self.pausedSession == session {
                    self.pausedSession = nil
                }
            }
            self.syncPlaybackMonitoring()
        }
    }

    private func endTriggerEpisode() {
        let shouldResume = pausedSession != nil && !userOverrodePause
        episodeActive = false
        episodeEvaluated = false

        if pauseInFlight {
            resumeAfterPauseCompletes = shouldResume
            if !shouldResume {
                clearPausedState()
            } else {
                userOverrodePause = false
            }
            return
        }

        if shouldResume {
            resumeOwnedSession()
        } else {
            clearPausedState()
        }
        userOverrodePause = false
        resumeAfterPauseCompletes = false
    }

    private func checkManualOverride() {
        guard let paused = pausedSession else { return }
        let triggering = triggeringBundleIdentifiers().union(episodeTriggerBundleIdentifiers)
        for session in latestSessions where session.isPlaying {
            if let bundle = session.bundleIdentifier, triggering.contains(bundle) {
                // The trigger app itself took over the media session, e.g. the
                // YouTube video being watched; ignore it.
                continue
            }
            if browserTriggerActive && session.bundleIdentifier == nil {
                // An unidentified session while browser playback plays could
                // be the video itself; never treat it as a manual resume.
                continue
            }
            if session.bundleIdentifier == paused.bundleIdentifier
                || store.settings.isMusicSourceEligible(bundleIdentifier: session.bundleIdentifier) {
                // The user resumed the paused music or started other eligible
                // media. Stop owning the pause so we neither re-pause nor
                // resume later.
                userOverrodePause = true
                pausedSession = nil
                return
            }
        }
    }

    private func resumeOwnedSession() {
        guard let session = pausedSession, !userOverrodePause else {
            clearPausedState()
            return
        }

        let triggering = triggeringBundleIdentifiers().union(episodeTriggerBundleIdentifiers)
        for current in latestSessions where current.isPlaying {
            if let bundle = current.bundleIdentifier, triggering.contains(bundle) {
                continue
            }
            if browserTriggerActive && current.bundleIdentifier == nil {
                continue
            }
            if current.bundleIdentifier == session.bundleIdentifier {
                // The same source is already playing, so the music resumed on
                // its own; nothing to do.
                clearPausedState()
                return
            }
            if store.settings.isMusicSourceEligible(bundleIdentifier: current.bundleIdentifier) {
                // A different eligible music app is already playing; do not
                // start a second one on top.
                clearPausedState()
                return
            }
        }

        clearPausedState()
        mediaSession.resume(session) { _ in }
    }

    private func clearPausedState() {
        pausedSession = nil
        userOverrodePause = false
        resumeAfterPauseCompletes = false
        episodeTriggerBundleIdentifiers.removeAll()
    }

    private func clearEpisodeState() {
        pausedSession = nil
        userOverrodePause = false
        resumeAfterPauseCompletes = false
        episodeTriggerBundleIdentifiers.removeAll()
    }

    // MARK: - Music source matching

    private func isEligibleMusicSession(_ session: MusicSession) -> Bool {
        guard session.isPlaying else { return false }
        guard store.settings.isMusicSourceEligible(bundleIdentifier: session.bundleIdentifier) else {
            return false
        }
        if let bundle = session.bundleIdentifier,
           triggeringBundleIdentifiers().contains(bundle) {
            return false
        }
        // While browser playback is triggering, a session with no identifiable
        // app could be the video itself; do not risk pausing it.
        if browserTriggerActive && session.bundleIdentifier == nil {
            return false
        }
        return true
    }

    private func triggeringBundleIdentifiers() -> Set<String> {
        var identifiers = Set<String>()
        let settings = store.settings
        if settings.musicBehaviorEnabled, settings.musicTriggerAppsEnabled {
            if let frontmost = frontmostBundleIdentifier,
               settings.isMusicTriggerApp(bundleIdentifier: frontmost) {
                identifiers.insert(frontmost)
            }
            for bundle in launchedTriggerApplications
            where settings.isMusicTriggerApp(bundleIdentifier: bundle) {
                identifiers.insert(bundle)
            }
        }
        if browserTriggerActive {
            if usesAnyBrowserAudioTrigger {
                identifiers.formUnion(anyBrowserTriggerBundleIdentifiers)
                identifiers.formUnion(
                    browserTriggerIdentifiers(for: playbackActivity.activeBundleIdentifiers)
                )
            } else if let browser = youTubeStatus?.browserBundleIdentifier {
                identifiers.insert(browser)
            }
        }
        return identifiers
    }

    // MARK: - Timer

    private func updateTimer() {
        // Supported systems use event-driven playback observation and one-shot
        // checks instead of a repeating poll timer. Only the legacy fallback on
        // systems without CoreAudio process objects keeps the timer.
        let needsPolling = running
            && store.settings.musicBehaviorEnabled
            && !playbackActivity.isSupported
            && (youTubeMonitoringActive
                || (episodeActive && !episodeEvaluated)
                || pausedSession != nil
                || pauseInFlight)

        if needsPolling {
            guard timer == nil else { return }
            let timer = Timer(timeInterval: pollInterval, repeats: true) { [weak self] _ in
                self?.poll()
            }
            // Let macOS coalesce this recurring wakeup with other timers.
            timer.tolerance = min(1.0, pollInterval * 0.2)
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else {
            timer?.invalidate()
            timer = nil
        }
    }
}
