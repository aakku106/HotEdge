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
    func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void)
    /// Clears cached polling state (called when YouTube detection stops).
    func reset()
}

extension YouTubePlaybackDetecting {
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

/// Automatically pauses background music while YouTube playback or a selected
/// app is triggering, then resumes only the music it paused itself.
///
/// All methods are expected on the main thread. Asynchronous callbacks from
/// the injected system adapters also arrive on the main thread.
final class MusicBehaviorController {
    private let store: SettingsStore
    private let mediaSession: any MusicSessionControlling
    private let youTubeDetector: any YouTubePlaybackDetecting
    private let playbackActivity: any MusicPlaybackActivityObserving
    private let pollInterval: TimeInterval

    private var timer: Timer?
    private var running = false
    /// Whether the YouTube detector is currently being polled. Polling only
    /// runs while background music is playing (or owned by HotEdge).
    private var youTubeMonitoringActive = false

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
        syncPlaybackMonitoring()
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
        if !settings.musicBehaviorEnabled || !settings.musicYouTubePauseEnabled {
            clearYouTubeState(resetDetector: true)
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

        evaluate()
    }

    func applicationDidActivate(_ bundleIdentifier: String?) {
        frontmostBundleIdentifier = bundleIdentifier
        launchedTriggerApplications.removeAll()
        evaluate()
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
        evaluate()
    }

    /// Polls the YouTube detector and (when needed) the media session. Exposed
    /// internally so tests can drive a tick without waiting on a timer.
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

    private var shouldMonitorYouTube: Bool {
        guard running,
              store.settings.musicBehaviorEnabled,
              store.settings.musicYouTubePauseEnabled else {
            return false
        }
        guard playbackActivity.isSupported else {
            // Older systems without CoreAudio process objects keep the
            // previous periodic behavior.
            return true
        }
        if pausedSession != nil || pauseInFlight {
            // HotEdge is holding music paused and must keep checking so it can
            // resume when the trigger ends.
            return true
        }
        return hasPlayingBackgroundMusicAudio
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

    private func playbackActivityDidChange() {
        guard running else { return }
        syncPlaybackMonitoring()
    }

    /// Starts YouTube polling only when there is background music to pause (or
    /// music HotEdge already paused), and stops it as soon as playback ends.
    private func syncPlaybackMonitoring() {
        guard running else {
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
        youTubeStatus = nil
        youTubeActive = false
        if resetDetector {
            youTubeDetector.reset()
        }
    }

    // MARK: - Trigger evaluation

    private var effectiveTriggerActive: Bool {
        guard running, store.settings.musicBehaviorEnabled else { return false }
        if youTubeTriggerActive { return true }
        return applicationTriggerActive
    }

    private var youTubeTriggerActive: Bool {
        guard store.settings.musicBehaviorEnabled,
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
        evaluate()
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
            if youTubeTriggerActive && session.bundleIdentifier == nil {
                // An unidentified session while YouTube plays could be the
                // video itself; never treat it as a manual resume.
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
            if youTubeTriggerActive && current.bundleIdentifier == nil {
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
        // While YouTube is playing, a session with no identifiable app could
        // be the YouTube video itself; do not risk pausing it.
        if youTubeTriggerActive && session.bundleIdentifier == nil {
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
        if youTubeTriggerActive, let browser = youTubeStatus?.browserBundleIdentifier {
            identifiers.insert(browser)
        }
        return identifiers
    }

    // MARK: - Timer

    private func updateTimer() {
        let needsPolling = running && store.settings.musicBehaviorEnabled && (
            youTubeMonitoringActive
                || (episodeActive && !episodeEvaluated)
                || pausedSession != nil
                || pauseInFlight
        )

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
