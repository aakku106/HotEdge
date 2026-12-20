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
        private(set) var resetCount = 0
        private(set) var pendingCompletions: [(YouTubePlaybackStatus?) -> Void] = []

        func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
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
        var activeBundleIdentifiers: Set<String> = ["com.spotify.client"]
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

    private func makeHarness(configure: (SettingsStore) -> Void = { _ in }) -> Harness {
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
            pollInterval: 3600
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
        store.settings.musicTriggerAppsEnabled = true
        store.settings.addMusicTriggerApp(triggerApp)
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

        harness.detector.status = youTubeStatus(playing: false, browser: "com.apple.Safari")
        harness.controller.poll()

        XCTAssertEqual(harness.media.resumedSessions, [spotify])
        XCTAssertEqual(harness.media.pausedSessions.count, 1)
    }

    func testYouTubeSkipsTriggeringBrowserSession() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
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
            store.settings.musicYouTubePauseEnabled = false
        }

        harness.controller.start()
        harness.controller.poll()

        XCTAssertEqual(harness.detector.fetchCount, 0)
    }

    func testYouTubeTriggerBrowserMediaDoesNotCountAsManualResume() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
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

        harness.detector.status = youTubeStatus(playing: false, browser: "com.apple.Safari")
        harness.controller.poll()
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
        harness.detector.status = youTubeStatus(playing: false, browser: "com.apple.Safari")
        harness.controller.poll()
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
        }
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive(["com.spotify.client"])

        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
        XCTAssertEqual(harness.media.pausedSessions, [spotify])
    }

    func testStoppingBackgroundMusicStopsYouTubePolling() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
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
        }
        harness.media.sessions = [safariPlaying, spotify]
        harness.detector.status = youTubeStatus(playing: true, browser: "com.apple.Safari")

        harness.controller.start()
        XCTAssertEqual(harness.media.pausedSessions, [spotify])

        harness.playbackActivity.setActive([])
        harness.detector.status = youTubeStatus(playing: false, browser: "com.apple.Safari")
        let fetchCount = harness.detector.fetchCount
        harness.controller.poll()

        XCTAssertGreaterThan(harness.detector.fetchCount, fetchCount)
        XCTAssertEqual(harness.media.resumedSessions, [spotify])
    }

    func testSelectedSourceOnlyMonitorsSelectedMusicAudio() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
            store.settings.musicSourceMode = .selected
            store.settings.musicSourceApps = [.music]
        }
        harness.playbackActivity.activeBundleIdentifiers = ["com.spotify.client"]
        harness.detector.status = youTubeStatus(playing: true)
        harness.media.sessions = [spotify]

        harness.controller.start()
        harness.controller.poll()
        XCTAssertEqual(harness.detector.fetchCount, 0)

        harness.playbackActivity.setActive(["com.apple.Music"])
        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
        XCTAssertTrue(harness.media.pausedSessions.isEmpty)
    }

    func testUnsupportedPlaybackObserverFallsBackToPolling() {
        let harness = makeHarness { store in
            store.settings.musicBehaviorEnabled = true
        }
        harness.playbackActivity.isSupported = false
        harness.playbackActivity.activeBundleIdentifiers = []
        harness.detector.status = nil

        harness.controller.start()

        XCTAssertGreaterThan(harness.detector.fetchCount, 0)
    }
}
