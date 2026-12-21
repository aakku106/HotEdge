import XCTest
@testable import HotEdgeCore

final class MusicBehaviorControllerTests: XCTestCase {
    // MARK: - Stubs

    private final class StubMediaSession: MusicSessionControlling {
        struct FetchRequest {
            let candidates: [String]
            let completion: ([MusicSession]) -> Void
        }

        struct ControlRequest {
            let session: MusicSession
            let completion: (Bool) -> Void
        }

        var sessions: [MusicSession] = []
        var completesFetchImmediately = true
        var completesPauseImmediately = true
        var completesResumeImmediately = true
        var pauseResult = true
        var resumeResult = true

        private(set) var fetchRequests: [FetchRequest] = []
        private(set) var pauseRequests: [ControlRequest] = []
        private(set) var resumeRequests: [ControlRequest] = []

        var fetchCandidates: [[String]] { fetchRequests.map(\.candidates) }
        var pausedSessions: [MusicSession] { pauseRequests.map(\.session) }
        var resumedSessions: [MusicSession] { resumeRequests.map(\.session) }

        func fetchSessions(
            candidateBundleIdentifiers: [String],
            completion: @escaping ([MusicSession]) -> Void
        ) {
            fetchRequests.append(FetchRequest(candidates: candidateBundleIdentifiers, completion: completion))
            if completesFetchImmediately {
                completion(sessions)
            }
        }

        func completeFetch(at index: Int, with sessions: [MusicSession]? = nil) {
            guard fetchRequests.indices.contains(index) else {
                return XCTFail("No pending fetch at \(index)")
            }
            fetchRequests[index].completion(sessions ?? self.sessions)
        }

        func pause(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
            pauseRequests.append(ControlRequest(session: session, completion: completion))
            if completesPauseImmediately {
                if pauseResult {
                    mark(session, playing: false)
                }
                completion(pauseResult)
            }
        }

        func completePause(at index: Int = 0, succeeded: Bool) {
            guard pauseRequests.indices.contains(index) else {
                return XCTFail("No pending pause at \(index)")
            }
            if succeeded {
                mark(pauseRequests[index].session, playing: false)
            }
            pauseRequests[index].completion(succeeded)
        }

        func resume(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
            resumeRequests.append(ControlRequest(session: session, completion: completion))
            if completesResumeImmediately {
                if resumeResult {
                    mark(session, playing: true)
                }
                completion(resumeResult)
            }
        }

        func completeResume(at index: Int = 0, succeeded: Bool) {
            guard resumeRequests.indices.contains(index) else {
                return XCTFail("No pending resume at \(index)")
            }
            if succeeded {
                mark(resumeRequests[index].session, playing: true)
            }
            resumeRequests[index].completion(succeeded)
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
        var completesImmediately = true
        private(set) var fetchCount = 0
        private(set) var fetchStatusCount = 0
        private(set) var fetchStatusNowCount = 0
        private(set) var resetCount = 0
        private(set) var pendingCompletions: [(YouTubePlaybackStatus?) -> Void] = []

        func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
            fetchStatusCount += 1
            fetch(completion)
        }

        func fetchStatusNow(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
            fetchStatusNowCount += 1
            fetch(completion)
        }

        private func fetch(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
            fetchCount += 1
            if completesImmediately {
                completion(status)
            } else {
                pendingCompletions.append(completion)
            }
        }

        func reset() {
            resetCount += 1
        }

        func complete(at index: Int, with status: YouTubePlaybackStatus?) {
            guard pendingCompletions.indices.contains(index) else {
                return XCTFail("No pending YouTube fetch at \(index)")
            }
            pendingCompletions[index](status)
        }
    }

    private final class StubPlaybackActivity: MusicPlaybackActivityObserving {
        var onChange: (() -> Void)?
        var isSupported = true
        var activeBundleIdentifiers: Set<String> = ["com.spotify.client", "com.apple.Safari"]
        private(set) var startCount = 0
        private(set) var stopCount = 0

        func startObserving() {
            startCount += 1
        }

        func stopObserving() {
            stopCount += 1
        }

        func setActive(_ bundleIdentifiers: Set<String>) {
            activeBundleIdentifiers = bundleIdentifiers
            onChange?()
        }
    }

    private struct Harness {
        let controller: MusicBehaviorController
        let store: SettingsStore
        let media: StubMediaSession
        let detector: StubYouTubeDetector
        let playbackActivity: StubPlaybackActivity
    }

    private func makeHarness(
        pollInterval: TimeInterval = 3600,
        configure: (SettingsStore) -> Void = { _ in }
    ) -> Harness {
        let suiteName = "HotEdgeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = SettingsStore(defaults: defaults)
        configure(store)
        let media = StubMediaSession()
        let detector = StubYouTubeDetector()
        let playbackActivity = StubPlaybackActivity()
        let controller = MusicBehaviorController(
            store: store,
            mediaSession: media,
            youTubeDetector: detector,
            playbackActivity: playbackActivity,
            pollInterval: pollInterval
        )
        return Harness(
            controller: controller,
            store: store,
            media: media,
            detector: detector,
            playbackActivity: playbackActivity
        )
    }

    // MARK: - Fixtures

    private let spotify = MusicSession(
        isPlaying: true,
        bundleIdentifier: "com.spotify.client",
        title: "Song",
        artist: "Artist"
    )

    private let music = MusicSession(
        isPlaying: true,
        bundleIdentifier: "com.apple.Music",
        title: "Track",
        artist: "Artist"
    )

    private let safariPlaying = MusicSession(
        isPlaying: true,
        bundleIdentifier: "com.apple.Safari",
        title: "Video - YouTube",
        artist: nil
    )

    private let safariPaused = MusicSession(
        isPlaying: false,
        bundleIdentifier: "com.apple.Safari",
        title: "Video - YouTube",
        artist: nil
    )

    private let triggerBundleIdentifier = "com.example.Trigger"
    private let triggerApp = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")

    private func youTubeStatus(
        playing: Bool = true,
        browser: String = "com.apple.Safari"
    ) -> YouTubePlaybackStatus {
        YouTubePlaybackStatus(
            isPlaying: playing,
            browserBundleIdentifier: browser,
            url: "https://www.youtube.com/watch?v=dQw4w9WgXcQ",
            title: "Video - YouTube"
        )
    }

    private func configureAppTrigger(_ store: SettingsStore) {
        store.settings.musicBehaviorEnabled = true
        store.settings.musicYouTubePauseEnabled = false
        store.settings.musicAnyBrowserAudioEnabled = false
        store.settings.musicTriggerAppsEnabled = true
        store.settings.addMusicTriggerApp(triggerApp)
    }

    private func configureAnyBrowserAudio(_ store: SettingsStore) {
        store.settings.musicBehaviorEnabled = true
        store.settings.musicAnyBrowserAudioEnabled = true
    }

    /// Simulates the browser no longer producing audio and the silence grace
    /// period expiring, without waiting for the real grace timer.
    private func simulateYouTubeBrowserAudioEnded(
        _ harness: Harness,
        remainingAudio: Set<String> = []
    ) {
        harness.playbackActivity.setActive(remainingAudio)
        harness.controller.youTubeSilenceGraceTimerFired()
    }

    // MARK: - Disabled by default

    func testDisabledByDefaultDoesNothing() {
        let harness = makeHarness()
        harness.detector.status = youTubeStatus()
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate("com.apple.Safari")
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    // MARK: - YouTube playback

    func testYouTubePlaybackPausesBackgroundMusicAndResumesWhenStopped() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()

        XCTAssertEqual(harness.media.pausedSessions, [spotify], "Spotify should be paused even when Safari owns Now Playing")
        XCTAssertEqual(
            harness.media.fetchCandidates.first,
            ["com.spotify.client", "com.apple.Music"],
            "any-detected mode queries the built-in music candidates"
        )
        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        simulateYouTubeBrowserAudioEnded(harness)

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testYouTubeSkipsTriggeringBrowserSession() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()

        XCTAssertTrue(harness.media.pausedSessions.isEmpty, "The browser playing YouTube is the trigger, not background music")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.detector.status = nil
        harness.controller.poll()

        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testYouTubeSkipsUnidentifiedSession() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [
            MusicSession(isPlaying: true, bundleIdentifier: nil, title: "Video", artist: nil)
        ]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()

        XCTAssertTrue(harness.media.pausedSessions.isEmpty, "An unidentified session could be the YouTube video itself")
    }

    func testYouTubePollsStopAfterDisablingYouTubeDetection() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicAnyBrowserAudioEnabled = false
            store.settings.musicYouTubePauseEnabled = false
        }

        harness.controller.start()
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
    }

    func testYouTubeTriggerBrowserMediaDoesNotCountAsManualResume() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // While paused, Safari remains in the session list but is still the
        // YouTube trigger; it must not cancel HotEdge's ownership.
        harness.media.sessions = [safariPlaying, MusicSession(
            isPlaying: false,
            bundleIdentifier: spotify.bundleIdentifier,
            title: spotify.title,
            artist: spotify.artist
        )]
        harness.controller.poll()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        simulateYouTubeBrowserAudioEnded(harness)
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    // MARK: - Application triggers

    func testApplicationTriggerPausesAndResumesOnActivationChange() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        XCTAssertEqual(harness.media.fetchCandidates, [["com.spotify.client", "com.apple.Music"]])
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testApplicationLaunchAndTerminateTriggers() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate("com.apple.finder")

        harness.controller.applicationDidLaunch(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.applicationDidTerminate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testActivatingAnotherAppEndsLaunchTrigger() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidLaunch(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // Another app becoming active ends the launch trigger even though the
        // launched app is still running.
        harness.controller.applicationDidActivate("com.example.Other")
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testLaunchOfUnselectedAppDoesNotTrigger() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidLaunch("com.example.Unselected")

        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testApplicationTriggerIgnoresAlreadyPausedMusicAndDoesNotResumeIt() {
        var pausedSpotify = spotify
        pausedSpotify.isPlaying = false
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [pausedSpotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty, "Manually paused music must stay paused")
    }

    func testUnavailableMediaSessionsAreIgnored() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = []

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        harness.controller.applicationDidActivate("com.apple.finder")

        XCTAssertFalse(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    // MARK: - Source modes

    func testSelectedModeQueriesSelectedCandidatesAndHonorsEligibility() {
        let customPlayer = MusicBehaviorApp(
            bundleIdentifier: "com.example.CustomPlayer",
            name: "Custom Player"
        )
        let harness = makeHarness { store in
            configureAppTrigger(store)
            store.settings.musicSourceMode = .selected
            store.settings.musicSourceApps = [customPlayer]
        }
        let customPlaying = MusicSession(
            isPlaying: true,
            bundleIdentifier: "com.example.CustomPlayer",
            title: "Song",
            artist: "Artist"
        )
        // Built-in music apps are playing too, but they are not selected.
        harness.media.sessions = [music, customPlaying, spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)

        XCTAssertEqual(harness.media.fetchCandidates, [["com.example.CustomPlayer"]])
        XCTAssertEqual(harness.media.pausedSessions, [customPlaying])

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.media.resumedSessions, [customPlaying])
    }

    func testSelectedModeIgnoresUnselectedPlayingSource() {
        let harness = makeHarness { store in
            configureAppTrigger(store)
            store.settings.musicSourceMode = .selected
            store.settings.musicSourceApps = [MusicBehaviorApp.music]
        }
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)

        XCTAssertEqual(harness.media.fetchCandidates, [["com.apple.Music"]])
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testAnyDetectedModePausesDetectedSession() {
        let harness = makeHarness(configure: configureAppTrigger)
        let vlc = MusicSession(
            isPlaying: true,
            bundleIdentifier: "org.videolan.vlc",
            title: "Video",
            artist: nil
        )
        harness.media.sessions = [vlc]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [vlc])

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.media.resumedSessions, [vlc])
    }

    // MARK: - Manual playback changes

    func testManualResumeStopsOwnership() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // User manually resumes Spotify while the trigger is still active.
        harness.media.sessions = [spotify]
        harness.controller.poll()

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty, "HotEdge must not toggle music the user resumed")
    }

    func testStartingAnotherEligibleSourceStopsOwnership() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.media.sessions = [music]
        harness.controller.poll()

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testAnotherPlayingSourcePreventsResume() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify, music]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty, "Do not start a second music app while another is playing")
    }

    // MARK: - Ordering, failures and lifecycle

    func testPauseFailureClearsOwnershipAndDoesNotResume() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.pauseResult = false
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testEndingTriggerWhilePauseIsInFlightResumesOnCompletion() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.completesPauseImmediately = false
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.media.completePause(at: 0, succeeded: true)
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testStaleSessionCallbackIsIgnored() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.completesFetchImmediately = false

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        harness.controller.poll()
        XCTAssertEqual(harness.media.fetchRequests.count, 2)

        harness.media.completeFetch(at: 0, with: [spotify])
        XCTAssertTrue(harness.media.pausedSessions.isEmpty, "A superseded fetch must not trigger a pause")

        harness.media.completeFetch(at: 1, with: [spotify])
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testStopDuringPauseInFlightResumesWhenPauseCompletes() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.completesPauseImmediately = false
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        harness.controller.stop()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.media.completePause(at: 0, succeeded: true)
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testStopResumesOwnedMusic() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.stop()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testLateYouTubeCallbackAfterStopIsIgnored() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.completesImmediately = false
        harness.media.sessions = [spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.pendingCompletions.count, 1)

        harness.controller.stop()
        harness.detector.complete(at: 0, with: youTubeStatus())

        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testStopAndDisablingYouTubeResetDetectorPollingState() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }

        harness.controller.start()
        harness.controller.stop()
        XCTAssertEqual(harness.detector.resetCount, 1)

        harness.controller.start()
        harness.store.settings.musicYouTubePauseEnabled = false
        harness.controller.settingsDidChange()
        XCTAssertEqual(harness.detector.resetCount, 2)
    }

    func testLateYouTubeCallbackAfterDisablingIsIgnored() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.completesImmediately = false
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.store.settings.musicBehaviorEnabled = false
        harness.controller.settingsDidChange()
        harness.detector.complete(at: 0, with: youTubeStatus())

        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    // MARK: - Overlapping triggers and settings changes

    func testOverlappingTriggersKeepMusicPausedUntilAllEnd() {
        let harness = makeHarness { store in
            configureAppTrigger(store)
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // A second trigger starts while YouTube is still playing.
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        // YouTube stops, but the application trigger is still active.
        simulateYouTubeBrowserAudioEnded(harness)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        // Only when the last trigger ends does the owned music resume once.
        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testDisablingMusicBehaviorResumesOwnedMusic() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.store.settings.musicBehaviorEnabled = false
        harness.controller.settingsDidChange()

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testDisablingYouTubeWhilePausedResumesOwnedMusic() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.store.settings.musicYouTubePauseEnabled = false
        harness.controller.settingsDidChange()

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testRemovingPausedSourceFromSelectionResumesIt() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.store.settings.musicSourceMode = .selected
        harness.store.settings.musicSourceApps = [MusicBehaviorApp.music]
        harness.controller.settingsDidChange()

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testDisablingAppTriggersEndsTrigger() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.store.settings.musicTriggerAppsEnabled = false
        harness.controller.settingsDidChange()

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    // MARK: - Background playback gate

    func testNoBackgroundMusicSkipsYouTubeAndSessionPolling() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.poll()
        harness.controller.applicationDidActivate("com.apple.finder")

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testBrowserAudioOnlyDoesNotPollYouTube() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.apple.WebKit.GPU",
            "com.apple.Safari"
        ]
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [safariPlaying]

        harness.controller.start()
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testStartingBackgroundMusicBeginsYouTubePollingAndPauses() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.apple.Safari"]
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testStoppingBackgroundMusicStopsYouTubePolling() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = nil
        harness.media.sessions = [spotify]

        harness.controller.start()
        XCTAssertGreaterThan(harness.detector.fetchCount, 0)

        let fetchCount = harness.detector.fetchCount
        harness.playbackActivity.setActive([])
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, fetchCount)
        XCTAssertEqual(harness.detector.resetCount, 1)
    }

    func testOwnedPauseKeepsMonitoringAfterMusicOutputStops() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        let fetchCount = harness.detector.fetchCount

        // Spotify was paused by HotEdge; browser audio is still playing, so
        // nothing should resume or re-poll YouTube.
        harness.playbackActivity.setActive(["com.apple.Safari"])
        harness.controller.poll()
        XCTAssertEqual(harness.detector.fetchCount, fetchCount)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        // Once the browser stops producing audio and the grace period passes,
        // owned music resumes.
        harness.playbackActivity.setActive([])
        harness.controller.youTubeSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testSelectedSourceOnlyMonitorsSelectedMusicAudio() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
            store.settings.musicSourceMode = .selected
            store.settings.musicSourceApps = [.music]
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.poll()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive(["com.apple.Music", "com.apple.Safari"])
        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testUnsupportedPlaybackObserverFallsBackToPolling() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.isSupported = false
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = nil

        harness.controller.start()

        XCTAssertGreaterThan(harness.detector.fetchStatusCount, 0)
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 0)
    }

    func testUnsupportedPlaybackObserverPollsAndResumesWhenYouTubeStops() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.isSupported = false
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.detector.status = youTubeStatus(playing: false, browser: "com.apple.Safari")
        harness.controller.poll()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    // MARK: - Event-driven YouTube detection

    func testPlayingMusicWithoutBrowserAudioSkipsYouTubeChecks() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testBrowserAudioStartChecksYouTubeOnceAndPauses() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // While YouTube remains active, app switches and manual ticks must not
        // re-check YouTube or re-issue the pause.
        harness.controller.applicationDidActivate("com.apple.finder")
        harness.controller.poll()
        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testActiveYouTubePlaybackDoesNotRunRepeatingTimer() {
        let harness = makeHarness(pollInterval: 0.01) { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertEqual(harness.media.fetchRequests.count, 1)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testBrowserAudioStopResumesOnlyAfterSilenceGrace() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]
        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // Browser audio stops; music must wait for the grace period.
        harness.playbackActivity.setActive([])
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.controller.youTubeSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testBrowserAudioReturningDuringGracePreventsResume() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]
        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive([])
        harness.playbackActivity.setActive(["com.apple.Safari"])
        harness.controller.youTubeSilenceGraceTimerFired()

        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testFailedFirstCheckRetriesUntilNowPlayingCatchesUp() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = nil
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])
        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.controller.youTubeCheckTimerFired()

        XCTAssertEqual(harness.detector.fetchCount, 2)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testBrowserAudioStoppingCancelsPendingYouTubeRetry() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = nil
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])
        XCTAssertEqual(harness.detector.fetchCount, 1)

        harness.playbackActivity.setActive(["com.spotify.client"])
        XCTAssertEqual(harness.detector.resetCount, 1)

        harness.detector.status = youTubeStatus(playing: true)
        harness.controller.youTubeCheckTimerFired()
        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testOtherBrowserAudioUsuallyHandsOffYouTubeOrResumes() {
        // Handoff to another browser that is playing YouTube keeps music paused.
        let handoff = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        handoff.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        handoff.media.sessions = [safariPlaying, spotify]
        handoff.controller.start()
        XCTAssertEqual(handoff.media.pausedSessions, [spotify])

        handoff.detector.status = youTubeStatus(playing: true, browser: "com.google.Chrome")
        handoff.playbackActivity.setActive(["com.google.Chrome"])
        handoff.controller.youTubeSilenceGraceTimerFired()
        XCTAssertTrue(handoff.media.resumedSessions.isEmpty)
        XCTAssertEqual(handoff.media.pausedSessions.count, 1)

        // When the other browser's audio is not YouTube, music resumes.
        let resume = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        resume.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        resume.media.sessions = [safariPlaying, spotify]
        resume.controller.start()
        XCTAssertEqual(resume.media.pausedSessions, [spotify])

        resume.detector.status = youTubeStatus(playing: false, browser: "com.google.Chrome")
        resume.playbackActivity.setActive(["com.google.Chrome"])
        resume.controller.youTubeSilenceGraceTimerFired()
        XCTAssertEqual(resume.media.resumedSessions, [spotify])
    }

    func testWebKitHelperAudioDrivesSafariYouTubeDetectionAndResume() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.WebKit.GPU"
        ]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 1)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive(["com.spotify.client"])
        harness.controller.youTubeSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testManualResumeFromPlaybackActivityReleasesOwnership() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]
        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // The user resumes Spotify via its own UI.
        harness.media.sessions = [safariPlaying, spotify]
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        // YouTube ends later; HotEdge must not toggle music the user resumed.
        harness.playbackActivity.setActive([])
        harness.controller.youTubeSilenceGraceTimerFired()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testTerminatingYouTubeBrowserEndsTriggerImmediately() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]
        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.applicationDidTerminate("com.apple.Safari")

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testBrowserActivationWhileAudioActiveRechecksYouTube() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.detector.status = nil
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 1)
        // Exhaust the bounded retries so no timer is pending.
        harness.controller.youTubeCheckTimerFired()
        harness.controller.youTubeCheckTimerFired()
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 3)

        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.controller.applicationDidActivate("com.apple.Safari")
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 4)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // Reactivating the browser while YouTube is active does not re-check.
        harness.controller.applicationDidActivate("com.apple.finder")
        harness.controller.applicationDidActivate("com.apple.Safari")
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 4)
    }

    func testMusicStartingWhileYouTubeActiveTriggersSessionFetchAndPause() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client", "com.apple.Safari"]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying]
        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 1)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.playbackActivity.setActive(["com.apple.Safari"])
        harness.media.sessions = [safariPlaying, spotify]
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testMusicStartingDuringActiveAppTriggerIsPaused() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.media.sessions = []

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.media.sessions = [spotify]
        harness.playbackActivity.setActive(["com.spotify.client"])

        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testManualResumeDuringAppTriggerDetectedFromPlaybackActivity() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // Pausing stops Spotify's audio output.
        harness.playbackActivity.setActive([])

        // The user resumes Spotify from its own UI.
        harness.media.sessions = [spotify]
        let fetchCount = harness.media.fetchRequests.count
        harness.playbackActivity.setActive(["com.spotify.client"])
        XCTAssertGreaterThan(harness.media.fetchRequests.count, fetchCount)

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testStartingAnotherEligibleSourceDuringAppTriggerDetectedFromPlaybackActivity() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        harness.playbackActivity.setActive([])

        harness.media.sessions = [music]
        harness.playbackActivity.setActive(["com.apple.Music"])

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testManualResumeDuringAppTriggerIsNotPausedAgainInSameEpisode() {
        let harness = makeHarness(configure: configureAppTrigger)
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        harness.playbackActivity.setActive([])

        // Manual resume releases ownership for the rest of the episode.
        harness.media.sessions = [spotify]
        harness.playbackActivity.setActive(["com.spotify.client"])
        harness.playbackActivity.setActive([])
        harness.playbackActivity.setActive(["com.spotify.client"])

        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    // MARK: - Any-browser audio trigger

    func testAnyBrowserAudioPausesWithoutYouTubeDetection() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
        XCTAssertEqual(harness.media.fetchCandidates.first, ["com.spotify.client", "com.apple.Music"])
    }

    func testAnyBrowserAudioWorksWithYouTubeToggleDisabled() {
        let harness = makeHarness { store in
            configureAnyBrowserAudio(store)
            store.settings.musicYouTubePauseEnabled = false
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.detector.fetchCount, 0)
    }

    func testAnyBrowserAudioStopResumesAfterGrace() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive([])
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        XCTAssertEqual(harness.detector.fetchCount, 0)
    }

    func testAnyBrowserAudioReturningDuringGracePreventsResume() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive([])
        harness.playbackActivity.setActive(["com.apple.Safari"])
        harness.controller.anyBrowserSilenceGraceTimerFired()

        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testAnyBrowserAudioWithoutMusicOnlyFetchesSessionsWhenMusicStarts() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = ["com.apple.Safari"]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        harness.media.sessions = [safariPlaying, spotify]
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testAnyBrowserAudioMapsWebKitHelperToSafariSession() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.WebKit.GPU"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testAnyBrowserAudioStaysActiveWhileAnotherBrowserPlaysAudio() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        // Safari stops but Chrome is still producing audio.
        harness.playbackActivity.setActive(["com.google.Chrome"])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testManualResumeDuringAnyBrowserAudioReleasesOwnership() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        harness.playbackActivity.setActive(["com.apple.Safari"])

        harness.media.sessions = [safariPlaying, spotify]
        harness.playbackActivity.setActive(["com.spotify.client", "com.apple.Safari"])

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }

    func testEnablingAnyBrowserAudioSkipsYouTubeDetectionAndKeepsPause() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicYouTubePauseEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        // YouTube detection runs while YouTube Pause is the active trigger.
        XCTAssertEqual(harness.detector.fetchStatusNowCount, 1)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        let detectorFetchCount = harness.detector.fetchCount

        // Enabling Any Browser Audio disables YouTube Pause (the toggles are
        // mutually exclusive), so detection must stop while the pause it owns
        // is kept.
        harness.store.settings.musicAnyBrowserAudioEnabled = true
        XCTAssertFalse(harness.store.settings.musicYouTubePauseEnabled)
        harness.controller.settingsDidChange()

        XCTAssertEqual(harness.detector.fetchCount, detectorFetchCount)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.detector.fetchCount, detectorFetchCount)
    }

    func testActiveAnyBrowserAudioDoesNotRunRepeatingTimer() {
        let harness = makeHarness(
            pollInterval: 0.01,
            configure: configureAnyBrowserAudio
        )
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        RunLoop.current.run(until: Date().addingTimeInterval(0.1))

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.fetchRequests.count, 1)
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testAnyBrowserAudioIgnoresUnsupportedBrowsersAndMapsChromiumHelpers() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        let chromePlaying = MusicSession(
            isPlaying: true,
            bundleIdentifier: "com.google.Chrome",
            title: "Video",
            artist: nil
        )
        harness.media.sessions = [chromePlaying, spotify]

        // Firefox is intentionally unsupported and must not trigger a pause.
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "org.mozilla.firefox"
        ]
        harness.controller.start()
        harness.playbackActivity.setActive([
            "com.spotify.client",
            "org.mozilla.firefox"
        ])
        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)

        // Chromium helper audio maps to Chrome so Chrome's own media session
        // is not mistaken for background music.
        harness.playbackActivity.setActive([
            "com.spotify.client",
            "com.google.Chrome.helper"
        ])
        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testAnyBrowserAudioOverlapsWithApplicationTrigger() {
        let harness = makeHarness { store in
            configureAppTrigger(store)
            store.settings.musicAnyBrowserAudioEnabled = true
        }
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.controller.applicationDidActivate(triggerBundleIdentifier)
        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertTrue(
            harness.media.resumedSessions.isEmpty,
            "The application trigger still holds the pause"
        )

        harness.controller.applicationDidActivate("com.apple.finder")
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testManualResumeDuringAnyBrowserAudioIsNotPausedAgainInSameEpisode() {
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.activeBundleIdentifiers = [
            "com.spotify.client",
            "com.apple.Safari"
        ]
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
        harness.playbackActivity.setActive(["com.apple.Safari"])

        // The user resumes Spotify while Safari is still producing audio.
        harness.media.sessions = [safariPlaying, spotify]
        harness.playbackActivity.setActive([
            "com.spotify.client",
            "com.apple.Safari"
        ])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)

        // Browser audio briefly stopping and returning in the same episode
        // must not re-pause the music the user resumed.
        harness.playbackActivity.setActive([])
        harness.playbackActivity.setActive([
            "com.spotify.client",
            "com.apple.Safari"
        ])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
        harness.playbackActivity.setActive([])
        harness.controller.anyBrowserSilenceGraceTimerFired()
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)

        // A new browser audio episode may pause it again.
        harness.playbackActivity.setActive([
            "com.spotify.client",
            "com.apple.Safari"
        ])
        XCTAssertEqual(harness.media.pausedSessions.count, 2)
    }

    func testUnsupportedPlaybackObserverLeavesAnyBrowserAudioDormant() {
        // Any Browser Audio relies entirely on CoreAudio process observation.
        // Without it the trigger stays dormant: the browser toggles are
        // mutually exclusive, so it must not silently fall back to YouTube
        // polling either.
        let harness = makeHarness(configure: configureAnyBrowserAudio)
        harness.playbackActivity.isSupported = false
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")
        harness.media.sessions = [safariPlaying, spotify]

        harness.controller.start()
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.fetchRequests.isEmpty)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
        XCTAssertTrue(harness.media.resumedSessions.isEmpty)
    }
}
