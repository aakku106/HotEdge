import Combine
import XCTest
@testable import HotEdgeCore

final class SettingsTests: XCTestCase {
    func testRoundTrip() throws {
        var settings = Settings()
        settings.leftEdge = .volume
        settings.rightEdge = .brightness
        settings.topEdge = .media
        settings.bottomEdge = .seek
        settings.leftEdgeEnabled = false
        settings.rightEdgeEnabled = false
        settings.topEdgeEnabled = false
        settings.bottomEdgeEnabled = false
        settings.edgeWidth = 0.24
        settings.sensitivity = 1.75
        settings.hapticsEnabled = false
        settings.hapticStrength = .strong
        settings.typingTapCooldown = 0.75
        settings.mediaStripReverse = true
        settings.topLeftCornerAction = .showDesktop
        settings.topRightCornerAction = .lockScreen
        settings.bottomLeftCornerAction = .mute
        settings.bottomRightCornerAction = .lowPowerMode
        settings.topLeftCornerEnabled = false
        settings.topRightCornerEnabled = false
        settings.bottomLeftCornerEnabled = false
        settings.bottomRightCornerEnabled = false
        settings.showMenuBarIcon = false
        settings.musicBehaviorEnabled = true
        settings.musicYouTubePauseEnabled = false
        settings.musicAnyBrowserAudioEnabled = true
        settings.musicTriggerAppsEnabled = false
        settings.musicTriggerApps = [MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")]
        settings.musicSourceMode = .selected
        settings.musicSourceApps = [.spotify]

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testDefaultSettingsMatchTunedPreset() {
        let settings = Settings()

        XCTAssertEqual(settings.edgeWidth, 0.05)
        XCTAssertEqual(settings.sensitivity, 1.1)
        XCTAssertEqual(settings.leftEdge, .brightness)
        XCTAssertEqual(settings.rightEdge, .volume)
        XCTAssertEqual(settings.topEdge, .seek)
        XCTAssertEqual(settings.bottomEdge, .media)
        XCTAssertTrue(settings.leftEdgeEnabled)
        XCTAssertTrue(settings.rightEdgeEnabled)
        XCTAssertTrue(settings.topEdgeEnabled)
        XCTAssertTrue(settings.bottomEdgeEnabled)
        XCTAssertTrue(settings.fineControlWithModifiers)
        XCTAssertFalse(settings.preciseSliding)
        XCTAssertEqual(settings.hapticStrength, .light)
        XCTAssertTrue(settings.openAtLogin)
        XCTAssertEqual(settings.typingTapCooldown, 1.0)
        XCTAssertTrue(settings.enabled)
        XCTAssertTrue(settings.showMenuBarIcon)
        XCTAssertFalse(settings.hasCompletedSetup)
        XCTAssertEqual(settings.action(for: .topLeft), .lockScreen)
        XCTAssertEqual(settings.action(for: .topRight), .mute)
        XCTAssertEqual(settings.action(for: .bottomLeft), .lowPowerMode)
        XCTAssertEqual(settings.action(for: .bottomRight), .showDesktop)
        for corner in Corner.allCases {
            XCTAssertTrue(settings.isCornerEnabled(corner), "\(corner) should be enabled by default")
        }
    }

    // MARK: - Music Behavior

    func testMusicBehaviorDefaults() {
        // Music Behavior is opt-in (off by default) so HotEdge never prompts
        // for the Automation permission right after first launch. When the
        // user enables it, Any Browser Audio is the default trigger; the two
        // browser toggles are mutually exclusive.
        let settings = Settings()

        XCTAssertFalse(settings.musicBehaviorEnabled)
        XCTAssertFalse(settings.musicYouTubePauseEnabled)
        XCTAssertTrue(settings.musicAnyBrowserAudioEnabled)
        XCTAssertTrue(settings.musicTriggerAppsEnabled)
        XCTAssertTrue(settings.musicTriggerApps.isEmpty)
        XCTAssertEqual(settings.musicSourceMode, .anyDetected)
        XCTAssertEqual(settings.musicSourceApps, [.spotify, .music])
        XCTAssertFalse(settings.hasMusicBehaviorWork, "Music Behavior is off by default")

        XCTAssertEqual(MusicSourceMode.anyDetected.label, "Any Detected Media App")
        XCTAssertEqual(MusicSourceMode.selected.label, "Selected Music Apps")
        XCTAssertEqual(MusicBehaviorApp.spotify.bundleIdentifier, "com.spotify.client")
        XCTAssertEqual(MusicBehaviorApp.music.bundleIdentifier, "com.apple.Music")
    }

    func testMusicBehaviorWorkRequiresEnabledTrigger() {
        // Music Behavior is off by default; Any Browser Audio is its default
        // trigger once the master switch is on.
        var settings = Settings()

        XCTAssertFalse(settings.hasMusicBehaviorWork, "Music Behavior is off by default")
        settings.musicBehaviorEnabled = true

        // With AnyBrowserAudio on (its default), musicBehaviorWork is active.
        XCTAssertTrue(settings.hasMusicBehaviorWork, "AnyBrowserAudio enabled by default")

        // Disable AnyBrowserAudio → work requires YouTube Pause or trigger apps.
        settings.musicAnyBrowserAudioEnabled = false
        // With YouTube Pause still disabled and no trigger apps, work is inactive.
        XCTAssertFalse(settings.hasMusicBehaviorWork, "No trigger apps, no YouTube Pause, no AnyBrowserAudio")

        // Enable YouTube Pause (with AnyBrowserAudio disabled).
        settings.musicYouTubePauseEnabled = true
        // YouTube Pause alone activates work.
        XCTAssertTrue(settings.hasMusicBehaviorWork, "YouTube Pause enabled activates work")

        // Disable YouTube Pause again.
        settings.musicYouTubePauseEnabled = false
        // Without AnyBrowserAudio or YouTube Pause or trigger apps, work is inactive.
        XCTAssertFalse(settings.hasMusicBehaviorWork, "No triggers active")

        // Add a trigger app.
        settings.addMusicTriggerApp(MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger"))
        // Trigger app alone activates work (when no YouTube/AnyBrowser).
        XCTAssertTrue(settings.hasMusicBehaviorWork, "Trigger app added activates work")

        // Disable trigger apps.
        settings.musicTriggerAppsEnabled = false
        // Without trigger apps, no YouTube/AnyBrowser, work is inactive.
        XCTAssertFalse(settings.hasMusicBehaviorWork, "Trigger apps disabled")

        // Disable Music Behavior entirely.
        settings.musicBehaviorEnabled = false
        // Master switch off → work inactive.
        XCTAssertFalse(settings.hasMusicBehaviorWork, "Music Behavior disabled")
    }

    func testMusicBehaviorBrowserTogglesAreMutuallyExclusive() {
        let suiteName = "HotEdgeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        let store = SettingsStore(defaults: defaults)

        // New defaults: Any Browser Audio on, YouTube Pause off.
        XCTAssertTrue(store.settings.musicAnyBrowserAudioEnabled)
        XCTAssertFalse(store.settings.musicYouTubePauseEnabled)

        // Turning YouTube Pause on disables Any Browser Audio.
        store.settings.musicYouTubePauseEnabled = true
        XCTAssertTrue(store.settings.musicYouTubePauseEnabled)
        XCTAssertFalse(store.settings.musicAnyBrowserAudioEnabled)

        // Turning YouTube Pause off does not re-enable the other toggle.
        store.settings.musicYouTubePauseEnabled = false
        XCTAssertFalse(store.settings.musicYouTubePauseEnabled)
        XCTAssertFalse(store.settings.musicAnyBrowserAudioEnabled)

        // Turning Any Browser Audio on disables YouTube Pause.
        store.settings.musicAnyBrowserAudioEnabled = true
        XCTAssertTrue(store.settings.musicAnyBrowserAudioEnabled)
        XCTAssertFalse(store.settings.musicYouTubePauseEnabled)

        // Turning it off does not enable the other toggle either.
        store.settings.musicAnyBrowserAudioEnabled = false
        XCTAssertFalse(store.settings.musicAnyBrowserAudioEnabled)
        XCTAssertFalse(store.settings.musicYouTubePauseEnabled)
    }

    func testPersistedBothBrowserTogglesNormalizeToAnyBrowserAudio() throws {
        // Data written before the toggles became mutually exclusive could
        // carry both; Any Browser Audio wins, matching the old runtime
        // precedence.
        let suiteName = "HotEdgeTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)

        var legacy = Settings()
        legacy.musicBehaviorEnabled = true
        legacy.musicYouTubePauseEnabled = true
        legacy.musicAnyBrowserAudioEnabled = true
        defaults.set(
            try JSONEncoder().encode(legacy),
            forKey: "io.github.aakku106.hotedge.settings.v1"
        )

        let store = SettingsStore(defaults: defaults)
        XCTAssertTrue(store.settings.musicAnyBrowserAudioEnabled)
        XCTAssertFalse(store.settings.musicYouTubePauseEnabled)
    }

    func testMusicBehaviorHelpersAndRoundTrip() throws {
        var settings = Settings()
        let trigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        let updatedTrigger = MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger Updated")
        let customSource = MusicBehaviorApp(bundleIdentifier: "com.example.Player", name: "Player")

        settings.addMusicTriggerApp(trigger)
        settings.addMusicTriggerApp(MusicBehaviorApp(bundleIdentifier: "   ", name: "Blank"))
        XCTAssertEqual(settings.musicTriggerApps, [trigger])
        XCTAssertTrue(settings.isMusicTriggerApp(bundleIdentifier: "com.example.Trigger"))
        XCTAssertFalse(settings.isMusicTriggerApp(bundleIdentifier: nil))
        XCTAssertFalse(settings.isMusicTriggerApp(bundleIdentifier: "com.example.Other"))

        settings.addMusicTriggerApp(updatedTrigger)
        XCTAssertEqual(settings.musicTriggerApps, [updatedTrigger], "Adding an existing app updates it in place")

        XCTAssertTrue(settings.isMusicSourceEligible(bundleIdentifier: "com.example.Any"))
        XCTAssertTrue(settings.isMusicSourceEligible(bundleIdentifier: nil), "Any-detected mode accepts unidentified media")
        settings.musicSourceMode = .selected
        XCTAssertTrue(settings.isMusicSourceEligible(bundleIdentifier: "com.spotify.client"))
        XCTAssertFalse(settings.isMusicSourceEligible(bundleIdentifier: "com.example.Any"))
        XCTAssertFalse(settings.isMusicSourceEligible(bundleIdentifier: nil))

        settings.musicSourceApps = []
        settings.addMusicSourceApp(customSource)
        settings.addMusicSourceApp(MusicBehaviorApp(bundleIdentifier: "", name: "Blank"))
        settings.addMusicSourceApp(MusicBehaviorApp(bundleIdentifier: "com.example.Player", name: "Player Updated"))
        XCTAssertEqual(
            settings.musicSourceApps,
            [MusicBehaviorApp(bundleIdentifier: "com.example.Player", name: "Player Updated")]
        )
        XCTAssertTrue(settings.isMusicSourceEligible(bundleIdentifier: "com.example.Player"))
        XCTAssertFalse(settings.isMusicSourceEligible(bundleIdentifier: "com.spotify.client"))

        settings.musicSourceApps.append(.spotify)
        settings.musicTriggerApps = [updatedTrigger]
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded, settings)

        settings.removeMusicTriggerApp(bundleIdentifier: "com.example.Trigger")
        XCTAssertTrue(settings.musicTriggerApps.isEmpty)
        settings.removeMusicSourceApp(bundleIdentifier: "com.spotify.client")
        XCTAssertEqual(settings.musicSourceApps.map(\.bundleIdentifier), ["com.example.Player"])
    }

    func testForgivingMusicBehaviorDecodingSkipsBadEntries() throws {
        let json = #"""
        {
            "sensitivity": 1.4,
            "musicBehaviorEnabled": true,
            "musicYouTubePauseEnabled": false,
            "musicAnyBrowserAudioEnabled": true,
            "musicTriggerAppsEnabled": false,
            "musicTriggerApps": [
                {"bundleIdentifier": "com.example.Trigger", "name": "Trigger"},
                {"name": "Missing ID"},
                42,
                {"bundleIdentifier": "com.example.Trigger", "name": "Duplicate"},
                {"bundleIdentifier": "", "name": "Empty"}
            ],
            "musicSourceMode": "not-a-real-mode",
            "musicSourceApps": [
                {"bundleIdentifier": "com.apple.Music", "name": "Music"},
                {"bundleIdentifier": "com.apple.Music", "name": "Duplicate"},
                "broken"
            ]
        }
        """#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let defaults = Settings()

        XCTAssertEqual(decoded.sensitivity, 1.4)
        XCTAssertTrue(decoded.musicBehaviorEnabled)
        XCTAssertFalse(decoded.musicYouTubePauseEnabled)
        XCTAssertTrue(decoded.musicAnyBrowserAudioEnabled)
        XCTAssertFalse(decoded.musicTriggerAppsEnabled)
        XCTAssertEqual(decoded.musicTriggerApps, [
            MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger")
        ])
        XCTAssertEqual(decoded.musicSourceMode, defaults.musicSourceMode)
        XCTAssertEqual(decoded.musicSourceApps, [.music])
    }

    func testMalformedMusicBehaviorArraysFallBackToDefaults() throws {
        let json = #"{"musicTriggerApps": 42, "musicSourceApps": "nope", "musicSourceMode": 7}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let defaults = Settings()

        XCTAssertEqual(decoded.musicTriggerApps, defaults.musicTriggerApps)
        XCTAssertEqual(decoded.musicSourceApps, defaults.musicSourceApps)
        XCTAssertEqual(decoded.musicSourceMode, defaults.musicSourceMode)
    }

    func testMusicBehaviorAppFromApplicationBundle() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HotEdgeMusicTests-\(UUID().uuidString)", isDirectory: true)
        let appURL = root.appendingPathComponent("Custom Player.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.CustomPlayer",
            "CFBundleDisplayName": "Custom Player"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))

        let app = try XCTUnwrap(MusicBehaviorApp(applicationURL: appURL))
        XCTAssertEqual(app.bundleIdentifier, "com.example.CustomPlayer")
        XCTAssertEqual(app.name, "Custom Player")
        XCTAssertNil(MusicBehaviorApp(applicationURL: root.appendingPathComponent("Missing.app")))
    }

    func testMusicBehaviorStorePersistsAcrossInstances() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        store.settings.musicBehaviorEnabled = true
        store.settings.addMusicTriggerApp(MusicBehaviorApp(bundleIdentifier: "com.example.Trigger", name: "Trigger"))
        store.settings.musicSourceMode = .selected
        store.settings.musicSourceApps = [.music]

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertTrue(reloaded.settings.musicBehaviorEnabled)
        XCTAssertEqual(reloaded.settings.musicTriggerApps.map(\.bundleIdentifier), ["com.example.Trigger"])
        XCTAssertEqual(reloaded.settings.musicSourceMode, .selected)
        XCTAssertEqual(reloaded.settings.musicSourceApps, [.music])

        reloaded.resetToDefaults()
        XCTAssertEqual(reloaded.settings.musicTriggerApps, [])
        XCTAssertEqual(reloaded.settings.musicSourceMode, .anyDetected)
        XCTAssertEqual(reloaded.settings.musicSourceApps, [.spotify, .music])
    }

    /// Old settings files must keep working: unknown future keys are ignored and
    /// missing keys fall back to defaults instead of failing to decode.
    func testForgivingDecoding() throws {
        let json = #"{"edgeWidth": 0.3, "somethingFromTheFuture": true}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let defaults = Settings()

        XCTAssertEqual(decoded.edgeWidth, 0.3)
        XCTAssertEqual(decoded.leftEdge, defaults.leftEdge)
        XCTAssertEqual(decoded.rightEdge, defaults.rightEdge)
        XCTAssertEqual(decoded.topEdge, defaults.topEdge)
        XCTAssertEqual(decoded.bottomEdge, defaults.bottomEdge)
        XCTAssertEqual(decoded.leftEdgeEnabled, defaults.leftEdgeEnabled)
        XCTAssertEqual(decoded.rightEdgeEnabled, defaults.rightEdgeEnabled)
        XCTAssertEqual(decoded.topEdgeEnabled, defaults.topEdgeEnabled)
        XCTAssertEqual(decoded.bottomEdgeEnabled, defaults.bottomEdgeEnabled)
        XCTAssertEqual(decoded.sensitivity, defaults.sensitivity)
        XCTAssertEqual(decoded.hapticsEnabled, defaults.hapticsEnabled)
        XCTAssertTrue(decoded.showMenuBarIcon, "settings saved before the option keep the icon")
        XCTAssertTrue(decoded.pausedApps.isEmpty)
        XCTAssertFalse(decoded.pausedUntilResumed)
        XCTAssertNil(decoded.pausedUntil)
        for corner in Corner.allCases {
            XCTAssertEqual(decoded.action(for: corner), defaults.action(for: corner))
            XCTAssertEqual(decoded.isCornerEnabled(corner), defaults.isCornerEnabled(corner))
        }
    }

    func testPauseStateTimedAndIndefinite() throws {
        let start = Date(timeIntervalSince1970: 1_000_000)
        var settings = Settings()

        XCTAssertEqual(settings.pauseOption, .none)
        XCTAssertFalse(settings.isPaused(at: start))

        settings.pause(for: 3600, from: start)
        XCTAssertEqual(settings.pauseOption, .timed(until: start.addingTimeInterval(3600)))
        XCTAssertTrue(settings.isPaused(at: start))
        XCTAssertTrue(settings.isPaused(at: start.addingTimeInterval(3599)))
        XCTAssertFalse(settings.isPaused(at: start.addingTimeInterval(3600)))
        XCTAssertFalse(settings.clearExpiredPause(at: start.addingTimeInterval(3599)))
        XCTAssertTrue(settings.clearExpiredPause(at: start.addingTimeInterval(3600)))
        XCTAssertEqual(settings.pauseOption, .none)

        settings.pauseIndefinitely()
        XCTAssertEqual(settings.pauseOption, .untilResumed)
        XCTAssertTrue(settings.isPaused(at: start.addingTimeInterval(1_000_000)))
        XCTAssertNil(settings.pausedUntil)
        XCTAssertFalse(settings.clearExpiredPause(at: start.addingTimeInterval(1_000_000)))

        settings.resume()
        XCTAssertEqual(settings.pauseOption, .none)
        XCTAssertFalse(settings.isPaused(at: start))

        settings.pause(for: 3600, from: start)
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded.pausedUntil?.timeIntervalSince1970 ?? 0, 1_003_600, accuracy: 0.001)
        XCTAssertFalse(decoded.pausedUntilResumed)
    }

    func testPausedAppsRoundTripAndHelpers() throws {
        var settings = Settings()
        settings.addPausedApp(PausedApp(bundleIdentifier: "com.apple.Preview", name: "Preview"))
        settings.addPausedApp(PausedApp(bundleIdentifier: "com.example.Sketch", name: "Sketch"))
        settings.addPausedApp(PausedApp(bundleIdentifier: "com.apple.Preview", name: "Preview (Updated)"))

        XCTAssertEqual(settings.pausedApps, [
            PausedApp(bundleIdentifier: "com.apple.Preview", name: "Preview (Updated)"),
            PausedApp(bundleIdentifier: "com.example.Sketch", name: "Sketch")
        ])
        XCTAssertTrue(settings.isPaused(bundleIdentifier: "com.example.Sketch"))
        XCTAssertFalse(settings.isPaused(bundleIdentifier: "com.apple.Safari"))
        XCTAssertFalse(settings.isPaused(bundleIdentifier: nil))

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded, settings)

        settings.removePausedApp(bundleIdentifier: "com.example.Sketch")
        XCTAssertEqual(settings.pausedApps.map(\.bundleIdentifier), ["com.apple.Preview"])
        XCTAssertFalse(settings.isPaused(bundleIdentifier: "com.example.Sketch"))
    }

    func testForgivingPausedAppsDecodingSkipsBadEntries() throws {
        let json = #"{"pausedApps": [{"bundleIdentifier": "com.example.Game", "name": "Game"}, {"name": "Missing ID"}, 42, {"bundleIdentifier": "com.example.Game", "name": "Duplicate"}, {"bundleIdentifier": "", "name": "Empty"}]}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.pausedApps, [
            PausedApp(bundleIdentifier: "com.example.Game", name: "Game")
        ])
    }

    func testPausedAppFromApplicationBundle() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HotEdgeTests-\(UUID().uuidString)", isDirectory: true)
        let appURL = root.appendingPathComponent("Example Game.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.ExampleGame",
            "CFBundleName": "Example Game"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))

        let app = try XCTUnwrap(PausedApp(applicationURL: appURL))
        XCTAssertEqual(app.bundleIdentifier, "com.example.ExampleGame")
        XCTAssertEqual(app.name, "Example Game")
        XCTAssertNil(PausedApp(applicationURL: root.appendingPathComponent("Missing.app")))
    }

    func testMiddleAppDefaults() {
        let settings = Settings()
        XCTAssertEqual(settings.middleApp(for: .top), .finder)
        XCTAssertEqual(settings.middleApp(for: .bottom), .music)
        XCTAssertEqual(settings.middleApp(for: .left), .alacritty)
        XCTAssertEqual(settings.middleApp(for: .right), .safari)
        XCTAssertEqual(EdgeMiddleApp.finder.bundleIdentifier, "com.apple.finder")
        XCTAssertEqual(EdgeMiddleApp.music.bundleIdentifier, "com.apple.Music")
        XCTAssertEqual(EdgeMiddleApp.alacritty.bundleIdentifier, "org.alacritty")
        XCTAssertEqual(EdgeMiddleApp.safari.bundleIdentifier, "com.apple.Safari")
        for edge in Edge.allCases {
            XCTAssertTrue(settings.isMiddleEnabled(edge), "\(edge) middle app should be enabled by default")
        }
    }

    func testMiddleAppHelpersAndRoundTrip() throws {
        var settings = Settings()
        let editor = EdgeMiddleApp(bundleIdentifier: "com.example.Editor", name: "Editor")
        let terminal = EdgeMiddleApp(bundleIdentifier: "com.example.Terminal", name: "Terminal")
        let notes = EdgeMiddleApp(bundleIdentifier: "com.example.Notes", name: "Notes")
        let browser = EdgeMiddleApp(bundleIdentifier: "com.example.Browser", name: "Browser")
        settings.setMiddleApp(editor, for: .left)
        settings.setMiddleApp(terminal, for: .right)
        settings.setMiddleApp(notes, for: .top)
        settings.setMiddleApp(browser, for: .bottom)
        settings.setMiddleEnabled(false, for: .left)
        settings.setMiddleEnabled(false, for: .bottom)

        XCTAssertEqual(settings.leftMiddleApp, editor)
        XCTAssertEqual(settings.rightMiddleApp, terminal)
        XCTAssertEqual(settings.topMiddleApp, notes)
        XCTAssertEqual(settings.bottomMiddleApp, browser)
        XCTAssertEqual(settings.middleApp(for: .left), editor)
        XCTAssertEqual(settings.middleApp(for: .right), terminal)
        XCTAssertEqual(settings.middleApp(for: .top), notes)
        XCTAssertEqual(settings.middleApp(for: .bottom), browser)
        XCTAssertFalse(settings.isMiddleEnabled(.left))
        XCTAssertTrue(settings.isMiddleEnabled(.right))
        XCTAssertTrue(settings.isMiddleEnabled(.top))
        XCTAssertFalse(settings.isMiddleEnabled(.bottom))

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(Settings.self, from: data)
        XCTAssertEqual(decoded, settings)
    }

    func testForgivingMiddleAppDecoding() throws {
        let json = #"""
        {
            "sensitivity": 1.4,
            "leftMiddleApp": {"bundleIdentifier": "", "name": "Empty ID"},
            "rightMiddleApp": 42,
            "topMiddleApp": {"bundleIdentifier": "com.example.Custom", "name": "Custom"},
            "bottomMiddleApp": {"bundleIdentifier": "com.example.OnlyID"},
            "leftMiddleEnabled": false,
            "bottomMiddleEnabled": false
        }
        """#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        let defaults = Settings()

        XCTAssertEqual(decoded.sensitivity, 1.4)
        XCTAssertEqual(decoded.leftMiddleApp, defaults.leftMiddleApp)
        XCTAssertEqual(decoded.rightMiddleApp, defaults.rightMiddleApp)
        XCTAssertEqual(decoded.topMiddleApp, EdgeMiddleApp(bundleIdentifier: "com.example.Custom", name: "Custom"))
        XCTAssertEqual(decoded.bottomMiddleApp, defaults.bottomMiddleApp)
        XCTAssertFalse(decoded.leftMiddleEnabled)
        XCTAssertTrue(decoded.rightMiddleEnabled)
        XCTAssertTrue(decoded.topMiddleEnabled)
        XCTAssertFalse(decoded.bottomMiddleEnabled)
    }

    func testMiddleAppFromApplicationBundle() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("HotEdgeMiddleTests-\(UUID().uuidString)", isDirectory: true)
        let appURL = root.appendingPathComponent("Example App.app", isDirectory: true)
        let contents = appURL.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let plist: [String: Any] = [
            "CFBundleIdentifier": "com.example.MiddleApp",
            "CFBundleDisplayName": "Middle App",
            "CFBundleName": "MiddleApp"
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist"))

        let app = try XCTUnwrap(EdgeMiddleApp(applicationURL: appURL))
        XCTAssertEqual(app.bundleIdentifier, "com.example.MiddleApp")
        XCTAssertEqual(app.name, "Middle App")
        XCTAssertNil(EdgeMiddleApp(applicationURL: root.appendingPathComponent("Missing.app")))
    }

    func testActionForEdge() {
        var settings = Settings()
        settings.leftEdge = .brightness
        settings.rightEdge = .volume
        settings.topEdge = .media
        settings.bottomEdge = .seek

        XCTAssertEqual(settings.action(for: .left), .brightness)
        XCTAssertEqual(settings.action(for: .right), .volume)
        XCTAssertEqual(settings.action(for: .top), .media)
        XCTAssertEqual(settings.action(for: .bottom), .seek)

        settings.setAction(.seek, for: .left)
        settings.setAction(.media, for: .right)
        settings.setAction(.volume, for: .top)
        settings.setAction(.brightness, for: .bottom)
        XCTAssertEqual(settings.leftEdge, .seek)
        XCTAssertEqual(settings.rightEdge, .media)
        XCTAssertEqual(settings.topEdge, .volume)
        XCTAssertEqual(settings.bottomEdge, .brightness)
    }

    func testEdgeEnabledHelpersAndMediaRequirement() {
        var settings = Settings()

        XCTAssertTrue(settings.isEdgeEnabled(.left))
        XCTAssertTrue(settings.isEdgeEnabled(.right))
        XCTAssertTrue(settings.isEdgeEnabled(.top))
        XCTAssertTrue(settings.isEdgeEnabled(.bottom))
        XCTAssertTrue(settings.hasEnabledMediaEdge, "bottom defaults to Media")

        settings.setEdgeEnabled(false, for: .bottom)
        XCTAssertFalse(settings.isEdgeEnabled(.bottom))
        XCTAssertFalse(settings.hasEnabledMediaEdge)

        settings.setEdgeEnabled(false, for: .top)
        settings.setAction(.media, for: .top)
        XCTAssertFalse(settings.hasEnabledMediaEdge, "a disabled Media edge does not need Accessibility")
        settings.setEdgeEnabled(true, for: .top)
        XCTAssertTrue(settings.hasEnabledMediaEdge)

        settings.setEdgeEnabled(false, for: .top)
        settings.setAction(.volume, for: .bottom)
        settings.setEdgeEnabled(true, for: .bottom)
        XCTAssertFalse(settings.hasEnabledMediaEdge, "enabled Volume edges are not Media edges")

        settings.setAction(.media, for: .left)
        XCTAssertTrue(settings.hasEnabledMediaEdge)
    }

    func testAccessibilityRequirementCoversNativeHUDAndMediaKeys() {
        var settings = Settings()

        XCTAssertTrue(settings.hasEnabledLevelEdge)
        XCTAssertTrue(settings.hasEnabledMuteCorner)
        XCTAssertTrue(settings.requiresAccessibility)

        settings.setAction(.seek, for: .left)
        settings.setAction(.seek, for: .right)
        settings.setAction(.lockScreen, for: .topRight)
        settings.setEdgeEnabled(false, for: .bottom)
        settings.setEdgeEnabled(false, for: .top)
        XCTAssertFalse(settings.hasEnabledLevelEdge)
        XCTAssertFalse(settings.hasEnabledMuteCorner)
        XCTAssertFalse(settings.requiresAccessibility)

        settings.setAction(.volume, for: .left)
        settings.setAction(.mute, for: .topRight)
        XCTAssertTrue(settings.hasEnabledLevelEdge)
        XCTAssertTrue(settings.hasEnabledMuteCorner)
        XCTAssertTrue(settings.requiresAccessibility)

        settings.setAction(.media, for: .top)
        settings.setEdgeEnabled(true, for: .top)
        XCTAssertTrue(settings.hasEnabledMediaEdge)
        XCTAssertTrue(settings.requiresAccessibility, "Media keys always need Accessibility")
    }

    func testCornerActionAndEnabledHelpers() {
        var settings = Settings()
        settings.setAction(.showDesktop, for: .topLeft)
        settings.setAction(.lowPowerMode, for: .topRight)
        settings.setAction(.mute, for: .bottomLeft)
        settings.setAction(.lockScreen, for: .bottomRight)

        XCTAssertEqual(settings.topLeftCornerAction, .showDesktop)
        XCTAssertEqual(settings.topRightCornerAction, .lowPowerMode)
        XCTAssertEqual(settings.bottomLeftCornerAction, .mute)
        XCTAssertEqual(settings.bottomRightCornerAction, .lockScreen)
        XCTAssertEqual(settings.action(for: .topLeft), .showDesktop)
        XCTAssertEqual(settings.action(for: .topRight), .lowPowerMode)
        XCTAssertEqual(settings.action(for: .bottomLeft), .mute)
        XCTAssertEqual(settings.action(for: .bottomRight), .lockScreen)

        settings.setCornerEnabled(false, for: .topLeft)
        settings.setCornerEnabled(false, for: .bottomRight)
        XCTAssertFalse(settings.isCornerEnabled(.topLeft))
        XCTAssertTrue(settings.isCornerEnabled(.topRight))
        XCTAssertTrue(settings.isCornerEnabled(.bottomLeft))
        XCTAssertFalse(settings.isCornerEnabled(.bottomRight))
        XCTAssertFalse(settings.topLeftCornerEnabled)
        XCTAssertTrue(settings.topRightCornerEnabled)
        XCTAssertTrue(settings.bottomLeftCornerEnabled)
        XCTAssertFalse(settings.bottomRightCornerEnabled)
    }

    func testLegacyQuickMuteMigratesToTopRightCornerAndIsNotEncoded() throws {
        let json = #"{"quickMuteEnabled": false, "sensitivity": 1.4}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        XCTAssertFalse(decoded.topRightCornerEnabled)
        XCTAssertEqual(decoded.topRightCornerAction, .mute)
        XCTAssertTrue(decoded.topLeftCornerEnabled)
        XCTAssertTrue(decoded.bottomLeftCornerEnabled)
        XCTAssertTrue(decoded.bottomRightCornerEnabled)
        XCTAssertEqual(decoded.sensitivity, 1.4)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("quickMuteEnabled"))
        XCTAssertTrue(text.contains("topRightCornerEnabled"))
    }

    func testNewCornerEnabledKeyWinsOverLegacyQuickMute() throws {
        let json = #"{"topRightCornerEnabled": true, "quickMuteEnabled": false}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        XCTAssertTrue(decoded.topRightCornerEnabled)

        let other = #"{"topRightCornerEnabled": false, "quickMuteEnabled": true}"#
        let decodedOther = try JSONDecoder().decode(Settings.self, from: Data(other.utf8))
        XCTAssertFalse(decodedOther.topRightCornerEnabled)
    }

    func testLegacyEdgeSwitchesMigrateAndFlipVerticalIsIgnored() throws {
        let json = #"{"topScrubEnabled": false, "mediaStripEnabled": false, "flipVerticalEdges": true}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        XCTAssertFalse(decoded.topEdgeEnabled)
        XCTAssertFalse(decoded.bottomEdgeEnabled)
        XCTAssertEqual(decoded.topEdge, .seek)
        XCTAssertEqual(decoded.bottomEdge, .media)
        XCTAssertTrue(decoded.leftEdgeEnabled)
        XCTAssertTrue(decoded.rightEdgeEnabled)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("flipVerticalEdges"))
        XCTAssertFalse(text.contains("topScrubEnabled"))
        XCTAssertFalse(text.contains("mediaStripEnabled"))
        XCTAssertTrue(text.contains("topEdgeEnabled"))
        XCTAssertTrue(text.contains("bottomEdgeEnabled"))
    }

    func testRemovedModeKeysAreIgnoredAndNotEncoded() throws {
        let json = #"{"requireModifier": "secondFinger", "mediaStripOneFinger": true, "sensitivity": 1.4}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        var expected = Settings()
        expected.sensitivity = 1.4
        XCTAssertEqual(decoded, expected)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("requireModifier"))
        XCTAssertFalse(text.contains("mediaStripOneFinger"))
    }

    func testRemovedTapToPlaySettingIsIgnoredAndNotEncoded() throws {
        let json = #"{"tapToPlayEnabled": true, "sensitivity": 1.4}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        var expected = Settings()
        expected.sensitivity = 1.4
        XCTAssertEqual(decoded, expected)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("tapToPlayEnabled"))
    }

    func testRemovedAppearanceSettingIsIgnoredAndNotEncoded() throws {
        let json = #"{"appearance": "dark", "sensitivity": 1.4}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        var expected = Settings()
        expected.sensitivity = 1.4
        XCTAssertEqual(decoded, expected)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("appearance"))
    }

    func testNewEdgeEnabledKeysWinOverLegacySwitches() throws {
        let json = #"{"topEdgeEnabled": true, "topScrubEnabled": false, "bottomEdgeEnabled": false, "mediaStripEnabled": true}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))

        XCTAssertTrue(decoded.topEdgeEnabled)
        XCTAssertFalse(decoded.bottomEdgeEnabled)
    }

    func testStorePersistsAcrossInstances() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        store.settings.sensitivity = 2.1
        store.settings.topEdge = .volume
        store.settings.bottomEdgeEnabled = false
        store.settings.addPausedApp(PausedApp(bundleIdentifier: "com.example.Game", name: "Game"))

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.sensitivity, 2.1)
        XCTAssertEqual(reloaded.settings.topEdge, .volume)
        XCTAssertFalse(reloaded.settings.bottomEdgeEnabled)
        XCTAssertEqual(reloaded.settings.pausedApps, [
            PausedApp(bundleIdentifier: "com.example.Game", name: "Game")
        ])
    }

    func testMigratesLegacySwipePadSettingsOnce() throws {
        let legacySuite = "io.github.aakku106.hotedge.legacy.\(UUID().uuidString)"
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let legacy = try XCTUnwrap(UserDefaults(suiteName: legacySuite))
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            legacy.removePersistentDomain(forName: legacySuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        // SwipePad 1.0.1's format, including its later-removed update key.
        let oldJSON = #"{"leftEdge": "volume", "rightEdge": "brightness", "sensitivity": 1.9, "mediaStripEnabled": false, "mediaStripOneFinger": true, "tripleTapPlayPause": false, "openAtLogin": true, "hasCompletedSetup": true, "automaticallyChecksForUpdates": false}"#
        legacy.set(Data(oldJSON.utf8), forKey: "io.github.slidesense.settings.v1")

        let store = SettingsStore(defaults: defaults, legacyDefaults: [legacy])
        XCTAssertEqual(store.settings.leftEdge, .volume)
        XCTAssertEqual(store.settings.rightEdge, .brightness)
        XCTAssertEqual(store.settings.sensitivity, 1.9)
        XCTAssertFalse(store.settings.bottomEdgeEnabled)
        XCTAssertTrue(store.settings.topEdgeEnabled)
        XCTAssertFalse(store.settings.tripleTapPlayPause)
        XCTAssertTrue(store.settings.openAtLogin)
        XCTAssertTrue(store.settings.hasCompletedSetup)
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertTrue(store.settings.pausedApps.isEmpty)
        let migratedData = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        let migratedText = String(decoding: migratedData, as: UTF8.self)
        XCTAssertFalse(migratedText.contains("mediaStripOneFinger"))
        XCTAssertFalse(migratedText.contains("automaticallyChecksForUpdates"))

        // Once migrated, the new copy wins over the old settings.
        store.settings.sensitivity = 0.5
        let reloaded = SettingsStore(defaults: defaults, legacyDefaults: [legacy])
        XCTAssertEqual(reloaded.settings.sensitivity, 0.5)
    }

    func testMigratesLegacySlideSenseSettings() throws {
        let (legacySuite, legacy) = try makeDefaults("legacy")
        let (suiteName, defaults) = try makeDefaults("tests")
        defer {
            legacy.removePersistentDomain(forName: legacySuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        // SlideSense 0.1.x's format, before SwipePad added its newer keys.
        let oldJSON = #"{"leftEdge": "volume", "rightEdge": "brightness", "edgeWidth": 0.27, "sensitivity": 1.6, "requireModifier": "option", "mediaStripEnabled": false, "appearance": "dark", "openAtLogin": true}"#
        legacy.set(Data(oldJSON.utf8), forKey: "io.github.slidesense.settings.v1")

        let store = SettingsStore(defaults: defaults, legacyDefaults: [legacy])
        XCTAssertEqual(store.settings.leftEdge, .volume)
        XCTAssertEqual(store.settings.rightEdge, .brightness)
        XCTAssertEqual(store.settings.edgeWidth, 0.27)
        XCTAssertEqual(store.settings.sensitivity, 1.6)
        XCTAssertFalse(store.settings.bottomEdgeEnabled)
        XCTAssertTrue(store.settings.openAtLogin)
        // Options that only arrived in later forks use their defaults.
        XCTAssertTrue(store.settings.topEdgeEnabled)
        XCTAssertEqual(store.settings.topEdge, .seek)
        XCTAssertEqual(store.settings.bottomEdge, .media)
        XCTAssertTrue(store.settings.tripleTapPlayPause)
        XCTAssertTrue(store.settings.leftEdgeEnabled)
        XCTAssertTrue(store.settings.rightEdgeEnabled)
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertTrue(store.settings.pausedApps.isEmpty)
        let migratedData = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        let migratedText = String(decoding: migratedData, as: UTF8.self)
        XCTAssertFalse(migratedText.contains("requireModifier"))
        XCTAssertFalse(migratedText.contains("mediaStripOneFinger"))
        XCTAssertFalse(migratedText.contains("appearance"))

        let reloaded = SettingsStore(defaults: defaults, legacyDefaults: [])
        XCTAssertEqual(reloaded.settings, store.settings)
    }

    func testSwipePadSettingsTakePriorityOverSlideSense() throws {
        let (swipePadSuite, swipePad) = try makeDefaults("swipepad")
        let (slideSenseSuite, slideSense) = try makeDefaults("slidesense")
        let (suiteName, defaults) = try makeDefaults("tests")
        defer {
            swipePad.removePersistentDomain(forName: swipePadSuite)
            slideSense.removePersistentDomain(forName: slideSenseSuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        swipePad.set(
            Data(#"{"sensitivity": 1.9, "mediaStripEnabled": false}"#.utf8),
            forKey: "io.github.slidesense.settings.v1"
        )
        slideSense.set(
            Data(#"{"sensitivity": 1.2, "mediaStripEnabled": true}"#.utf8),
            forKey: "io.github.slidesense.settings.v1"
        )

        let store = SettingsStore(defaults: defaults, legacyDefaults: [swipePad, slideSense])
        XCTAssertEqual(store.settings.sensitivity, 1.9)
        XCTAssertFalse(store.settings.bottomEdgeEnabled)
    }

    func testMigrationSkipsMalformedLegacyDataAndFallsBack() throws {
        let (swipePadSuite, swipePad) = try makeDefaults("swipepad")
        let (slideSenseSuite, slideSense) = try makeDefaults("slidesense")
        let (suiteName, defaults) = try makeDefaults("tests")
        defer {
            swipePad.removePersistentDomain(forName: swipePadSuite)
            slideSense.removePersistentDomain(forName: slideSenseSuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        swipePad.set(
            Data("{not json".utf8),
            forKey: "io.github.slidesense.settings.v1"
        )
        slideSense.set(
            Data(#"{"sensitivity": 1.4, "topScrubEnabled": false}"#.utf8),
            forKey: "io.github.slidesense.settings.v1"
        )

        let store = SettingsStore(defaults: defaults, legacyDefaults: [swipePad, slideSense])
        XCTAssertEqual(store.settings.sensitivity, 1.4)
        XCTAssertFalse(store.settings.topEdgeEnabled)
        XCTAssertNotNil(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
    }

    func testExistingHotEdgeSettingsWinOverLegacySettings() throws {
        let (swipePadSuite, swipePad) = try makeDefaults("swipepad")
        let (slideSenseSuite, slideSense) = try makeDefaults("slidesense")
        let (suiteName, defaults) = try makeDefaults("tests")
        defer {
            swipePad.removePersistentDomain(forName: swipePadSuite)
            slideSense.removePersistentDomain(forName: slideSenseSuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        var current = Settings()
        current.sensitivity = 0.65
        current.bottomEdgeEnabled = false
        defaults.set(
            try JSONEncoder().encode(current),
            forKey: "io.github.aakku106.hotedge.settings.v1"
        )
        swipePad.set(
            Data(#"{"sensitivity": 1.9, "mediaStripEnabled": true}"#.utf8),
            forKey: "io.github.slidesense.settings.v1"
        )
        slideSense.set(
            Data(#"{"sensitivity": 1.2, "mediaStripEnabled": true}"#.utf8),
            forKey: "io.github.slidesense.settings.v1"
        )

        let store = SettingsStore(defaults: defaults, legacyDefaults: [swipePad, slideSense])
        XCTAssertEqual(store.settings.sensitivity, 0.65)
        XCTAssertFalse(store.settings.bottomEdgeEnabled)

        let storedData = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        XCTAssertEqual(try JSONDecoder().decode(Settings.self, from: storedData).sensitivity, 0.65)
    }

    func testResetToDefaults() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        store.settings.edgeWidth = 0.4
        store.resetToDefaults()

        XCTAssertEqual(store.settings, Settings())
    }

    func testDeveloperBuildForcesMenuBarVisibleAndLoginDisabled() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        // Simulates settings copied from production HotEdge.
        let raw = #"{"sensitivity": 1.9, "showMenuBarIcon": false, "openAtLogin": true}"#
        defaults.set(Data(raw.utf8), forKey: "io.github.aakku106.hotedge.settings.v1")

        let store = SettingsStore(defaults: defaults, isDeveloperBuild: true)
        XCTAssertEqual(store.settings.sensitivity, 1.9)
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)

        let persisted = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        let stored = try JSONDecoder().decode(Settings.self, from: persisted)
        XCTAssertTrue(stored.showMenuBarIcon)
        XCTAssertFalse(stored.openAtLogin)
        XCTAssertEqual(stored.sensitivity, 1.9)

        // Neither whole-value writes, SwiftUI-style property mutations nor
        // key-path bindings can bypass the developer-build restrictions.
        store.settings.showMenuBarIcon = false
        store.settings.openAtLogin = true
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)

        let menuBarKeyPath: ReferenceWritableKeyPath<SettingsStore, Bool> = \.settings.showMenuBarIcon
        let loginKeyPath: ReferenceWritableKeyPath<SettingsStore, Bool> = \.settings.openAtLogin
        store[keyPath: menuBarKeyPath] = false
        store[keyPath: loginKeyPath] = true
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)

        var edited = store.settings
        edited.showMenuBarIcon = false
        edited.openAtLogin = true
        edited.sensitivity = 1.2
        store.settings = edited
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)
        XCTAssertEqual(store.settings.sensitivity, 1.2)

        let updatedData = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        let updated = try JSONDecoder().decode(Settings.self, from: updatedData)
        XCTAssertTrue(updated.showMenuBarIcon)
        XCTAssertFalse(updated.openAtLogin)
        XCTAssertEqual(updated.sensitivity, 1.2)
    }

    func testDeveloperBuildNormalizesMigratedLegacySettings() throws {
        let (legacySuite, legacy) = try makeDefaults("legacy")
        let (suiteName, defaults) = try makeDefaults("tests")
        defer {
            legacy.removePersistentDomain(forName: legacySuite)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let oldJSON = #"{"sensitivity": 1.7, "showMenuBarIcon": false, "openAtLogin": true}"#
        legacy.set(Data(oldJSON.utf8), forKey: "io.github.slidesense.settings.v1")

        let store = SettingsStore(
            defaults: defaults,
            legacyDefaults: [legacy],
            isDeveloperBuild: true
        )
        XCTAssertEqual(store.settings.sensitivity, 1.7)
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)

        let migratedData = try XCTUnwrap(defaults.data(forKey: "io.github.aakku106.hotedge.settings.v1"))
        let migrated = try JSONDecoder().decode(Settings.self, from: migratedData)
        XCTAssertTrue(migrated.showMenuBarIcon)
        XCTAssertFalse(migrated.openAtLogin)
    }

    func testDeveloperBuildResetToDefaultsKeepsRestrictions() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults, isDeveloperBuild: true)
        store.settings.edgeWidth = 0.4
        store.resetToDefaults()

        XCTAssertEqual(store.settings.edgeWidth, Settings().edgeWidth)
        XCTAssertTrue(store.settings.showMenuBarIcon)
        XCTAssertFalse(store.settings.openAtLogin)
    }

    func testProductionStoreKeepsMenuBarAndLoginPreferences() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let raw = #"{"showMenuBarIcon": false, "openAtLogin": true}"#
        defaults.set(Data(raw.utf8), forKey: "io.github.aakku106.hotedge.settings.v1")

        let store = SettingsStore(defaults: defaults, isDeveloperBuild: false)
        XCTAssertFalse(store.settings.showMenuBarIcon)
        XCTAssertTrue(store.settings.openAtLogin)
    }

    func testProductionNeverMigratesXHotEdgeSettings() {
        XCTAssertEqual(
            SettingsStore.legacyDomainIdentifiers,
            ["io.github.m-alixon.swipepad", "io.github.slidesense"]
        )
        XCTAssertFalse(
            SettingsStore.legacyDomainIdentifiers.contains(HotEdgeBuild.developerBundleIdentifier)
        )
        XCTAssertEqual(HotEdgeBuild.developerBundleIdentifier, "io.github.aakku106.xhotedge")
        XCTAssertFalse(HotEdgeBuild.isDeveloper(identifier: HotEdgeBuild.productionBundleIdentifier))
    }

    func testPerRegionSensitivityKeysAreIgnoredInFavorOfGlobalSensitivity() throws {
        let json = #"{"sensitivity": 1.6, "topScrubSensitivity": 2.4, "mediaStripSensitivity": 0.5}"#
        let decoded = try JSONDecoder().decode(Settings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.sensitivity, 1.6)

        let encoded = try JSONEncoder().encode(decoded)
        let text = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(text.contains("topScrubSensitivity"))
        XCTAssertFalse(text.contains("mediaStripSensitivity"))
    }

    func testSettingsChangePostsNotification() throws {
        let suiteName = "io.github.aakku106.hotedge.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        let expectation = expectation(forNotification: .hotEdgeSettingsDidChange, object: store)
        store.settings.sensitivity = 1.2
        wait(for: [expectation], timeout: 1)
    }

    func testSettingsChangesPublishObjectWillChange() throws {
        let (suiteName, defaults) = try makeDefaults("willChange")
        defer {
            defaults.removePersistentDomain(forName: suiteName)
        }

        let store = SettingsStore(defaults: defaults)
        var changes = 0
        let cancellable = store.objectWillChange.sink { changes += 1 }
        defer { cancellable.cancel() }

        var settings = store.settings
        settings.leftEdge = .media
        store.settings = settings
        XCTAssertEqual(changes, 1)

        // Writing an identical value is ignored and must not notify SwiftUI.
        store.settings = settings
        XCTAssertEqual(changes, 1)
    }

    private func makeDefaults(_ label: String) throws -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "io.github.aakku106.hotedge.\(label).\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        return (suiteName, defaults)
    }
}
