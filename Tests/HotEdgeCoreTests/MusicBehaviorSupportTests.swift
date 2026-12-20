import XCTest
@testable import HotEdgeCore

final class MusicBehaviorSupportTests: XCTestCase {
    // MARK: - Now Playing parsing

    func testNowPlayingParseStateReadsFullSnapshot() {
        let json = #"""
        {
            "isPlaying": true,
            "elapsed": 42.5,
            "duration": 180,
            "title": "  Song Title  ",
            "artist": "Artist",
            "bundleIdentifier": "com.spotify.client"
        }
        """#
        let state = NowPlayingController.parseState(json)
        XCTAssertEqual(
            state,
            NowPlayingController.PlaybackState(
                isPlaying: true,
                elapsed: 42.5,
                duration: 180,
                title: "Song Title",
                artist: "Artist",
                bundleIdentifier: "com.spotify.client"
            )
        )
    }

    func testNowPlayingParseStateDefaultsMissingAndBlankFields() {
        let json = #"{"isPlaying": false, "title": "   ", "artist": ""}"#
        let state = NowPlayingController.parseState(json)

        XCTAssertEqual(state?.isPlaying, false)
        XCTAssertEqual(state?.elapsed, 0)
        XCTAssertEqual(state?.duration, 0)
        XCTAssertNil(state?.title)
        XCTAssertNil(state?.artist)
        XCTAssertNil(state?.bundleIdentifier)
    }

    func testNowPlayingParseStateRejectsUnavailableOutput() {
        XCTAssertNil(NowPlayingController.parseState("none"))
        XCTAssertNil(NowPlayingController.parseState(""))
        XCTAssertNil(NowPlayingController.parseState("not json"))
        XCTAssertNil(NowPlayingController.parseState("[1, 2, 3]"))
    }

    // MARK: - System media-session parsing

    func testParsePlaybackStateReadsPlayingPausedAndStopped() {
        XCTAssertEqual(
            SystemMusicSessionController.parsePlaybackState(
                "playing\nSong\nArtist\n",
                bundleIdentifier: "com.spotify.client"
            ),
            MusicSession(
                isPlaying: true,
                bundleIdentifier: "com.spotify.client",
                title: "Song",
                artist: "Artist"
            )
        )
        XCTAssertEqual(
            SystemMusicSessionController.parsePlaybackState(
                "paused\nSong\n",
                bundleIdentifier: "com.apple.Music"
            ),
            MusicSession(
                isPlaying: false,
                bundleIdentifier: "com.apple.Music",
                title: "Song",
                artist: nil
            )
        )
        XCTAssertEqual(
            SystemMusicSessionController.parsePlaybackState(
                "stopped\n\n\n",
                bundleIdentifier: "com.apple.Music"
            ),
            MusicSession(
                isPlaying: false,
                bundleIdentifier: "com.apple.Music",
                title: nil,
                artist: nil
            )
        )
    }

    func testParsePlaybackStateTrimsAndRejectsUnknownOutput() {
        let parsed = SystemMusicSessionController.parsePlaybackState(
            "  PLAYING \n  Song  \n  Artist  ",
            bundleIdentifier: "com.example.Player"
        )
        XCTAssertEqual(parsed?.isPlaying, true)
        XCTAssertEqual(parsed?.title, "Song")
        XCTAssertEqual(parsed?.artist, "Artist")

        XCTAssertNil(SystemMusicSessionController.parsePlaybackState("", bundleIdentifier: "com.example.Player"))
        XCTAssertNil(SystemMusicSessionController.parsePlaybackState("buffering\nSong\nArtist", bundleIdentifier: "com.example.Player"))
    }

    func testSessionFromNowPlayingState() {
        let state = NowPlayingController.PlaybackState(
            isPlaying: true,
            elapsed: 1,
            duration: 2,
            title: "Song",
            artist: "Artist",
            bundleIdentifier: "com.spotify.client"
        )
        XCTAssertEqual(
            SystemMusicSessionController.session(from: state),
            MusicSession(
                isPlaying: true,
                bundleIdentifier: "com.spotify.client",
                title: "Song",
                artist: "Artist"
            )
        )
    }

    func testPlaybackQueryAndControlScriptsEscapeBundleIdentifier() {
        let query = SystemMusicSessionController.playbackQueryScript(bundleIdentifier: "com.spotify.client")
        XCTAssertTrue(query.contains(#"tell application id "com.spotify.client""#))
        XCTAssertTrue(query.contains("player state is playing"))
        XCTAssertTrue(query.contains("name of current track"))

        let pause = SystemMusicSessionController.controlScript(bundleIdentifier: "com.spotify.client", command: "pause")
        XCTAssertTrue(pause.contains(#"tell application id "com.spotify.client""#))
        XCTAssertTrue(pause.contains("pause"))

        let play = SystemMusicSessionController.controlScript(bundleIdentifier: "com.apple.Music", command: "play")
        XCTAssertTrue(play.contains("play"))

        let escaped = SystemMusicSessionController.controlScript(
            bundleIdentifier: #"com.example."Quoted"\App"#,
            command: "pause"
        )
        XCTAssertTrue(escaped.contains(#"tell application id "com.example.\"Quoted\"\\App""#))

        let playPause = SystemMusicSessionController.controlScript(
            bundleIdentifier: "com.spotify.client",
            command: "playpause"
        )
        XCTAssertTrue(playPause.contains("playpause"))
    }

    // MARK: - YouTube detection helpers

    func testSupportedBrowsersExcludeFirefox() {
        let names = YouTubePlaybackDetector.supportedBrowserNames
        XCTAssertEqual(
            names,
            ["Safari", "Google Chrome", "Arc", "Brave Browser", "Microsoft Edge", "Vivaldi", "Opera", "Chromium"]
        )
        XCTAssertFalse(names.contains("Firefox"))
        XCTAssertEqual(YouTubePlaybackDetector.supportedBrowsers.first?.bundleIdentifier, "com.apple.Safari")
    }

    func testPageInfoAndOpenTabsScriptsUseBrowserSpecificTitleProperty() {
        let safari = YouTubePlaybackDetector.supportedBrowsers[0]
        let safariPageScript = YouTubePlaybackDetector.pageInfoScript(for: safari)
        XCTAssertTrue(safariPageScript.contains("name of current tab of front window"))
        XCTAssertFalse(safariPageScript.contains("title of current tab"))

        let safariTabsScript = YouTubePlaybackDetector.openTabsScript(for: safari)
        XCTAssertTrue(safariTabsScript.contains("set tabTitle to name of t"))
        XCTAssertFalse(safariTabsScript.contains("title of t"))

        let chrome = YouTubePlaybackDetector.supportedBrowsers[1]
        let chromePageScript = YouTubePlaybackDetector.pageInfoScript(for: chrome)
        XCTAssertTrue(chromePageScript.contains("title of active tab of front window"))

        let chromeTabsScript = YouTubePlaybackDetector.openTabsScript(for: chrome)
        XCTAssertTrue(chromeTabsScript.contains("set tabTitle to title of t"))
    }

    func testParseTabList() {
        let output = "https://www.youtube.com/watch?v=abc\u{1F}My Video - YouTube\u{1E}"
            + "https://example.com\u{1F}Example\u{1E}"
            + "  \u{1E}none\u{1E}"
            + "https://youtu.be/xyz\u{1F}\u{1E}"
        let tabs = YouTubePlaybackDetector.parseTabList(output)
        XCTAssertEqual(tabs.count, 3)
        XCTAssertEqual(tabs[0].url, "https://www.youtube.com/watch?v=abc")
        XCTAssertEqual(tabs[0].title, "My Video - YouTube")
        XCTAssertEqual(tabs[1].url, "https://example.com")
        XCTAssertEqual(tabs[1].title, "Example")
        XCTAssertEqual(tabs[2].url, "https://youtu.be/xyz")
        XCTAssertEqual(tabs[2].title, "")
        XCTAssertTrue(YouTubePlaybackDetector.parseTabList(nil).isEmpty)
        XCTAssertTrue(YouTubePlaybackDetector.parseTabList("").isEmpty)
    }

    func testYouTubeWatchURLDetection() {
        let watchURLs = [
            "https://www.youtube.com/watch?v=abc",
            "https://youtube.com/watch?v=abc",
            "https://m.youtube.com/watch?v=abc",
            "https://www.youtube.com/watch/abc",
            "https://www.youtube.com/shorts/abc",
            "https://www.youtube.com/live/abc",
            "https://www.youtube.com/embed/abc",
            "https://youtu.be/abc",
            "  https://youtu.be/abc  "
        ]
        for url in watchURLs {
            XCTAssertTrue(YouTubePlaybackDetector.isYouTubeWatchURL(url), "\(url) should be detected as YouTube playback")
        }

        let otherURLs = [
            "",
            "not a url",
            "https://www.youtube.com/",
            "https://www.youtube.com/feed/subscriptions",
            "https://www.youtube.com/results?search_query=test",
            "https://music.youtube.com/watch?v=abc",
            "https://notyoutube.com/watch?v=abc",
            "https://example.com/watch?v=abc",
            "https://youtu.be/"
        ]
        for url in otherURLs {
            XCTAssertFalse(YouTubePlaybackDetector.isYouTubeWatchURL(url), "\(url) should not be treated as YouTube playback")
        }
    }

    func testParsePageInfo() {
        let parsed = YouTubePlaybackDetector.parsePageInfo("https://www.youtube.com/watch?v=abc\nMy Video\n")
        XCTAssertEqual(parsed?.url, "https://www.youtube.com/watch?v=abc")
        XCTAssertEqual(parsed?.title, "My Video")

        let noTitle = YouTubePlaybackDetector.parsePageInfo("https://youtu.be/abc")
        XCTAssertEqual(noTitle?.url, "https://youtu.be/abc")
        XCTAssertEqual(noTitle?.title, "")

        XCTAssertNil(YouTubePlaybackDetector.parsePageInfo(nil))
        XCTAssertNil(YouTubePlaybackDetector.parsePageInfo(""))
        XCTAssertNil(YouTubePlaybackDetector.parsePageInfo("   "))
        XCTAssertNil(YouTubePlaybackDetector.parsePageInfo("none"))
        XCTAssertNil(YouTubePlaybackDetector.parsePageInfo("  NONE  "))

        let multilineTitle = YouTubePlaybackDetector.parsePageInfo("https://youtu.be/abc\nLine one\nLine two")
        XCTAssertEqual(multilineTitle?.url, "https://youtu.be/abc")
        XCTAssertEqual(multilineTitle?.title, "Line one\nLine two")
    }

    func testParsePlaybackResult() {
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("true"), true)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("TRUE\n"), true)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("1"), true)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("yes"), true)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("false"), false)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("0"), false)
        XCTAssertEqual(YouTubePlaybackDetector.parsePlaybackResult("no"), false)
        XCTAssertNil(YouTubePlaybackDetector.parsePlaybackResult(nil))
        XCTAssertNil(YouTubePlaybackDetector.parsePlaybackResult(""))
        XCTAssertNil(YouTubePlaybackDetector.parsePlaybackResult("none"))
    }

    func testMatchesNowPlayingByBundleOrTitle() {
        let safariPlaying = NowPlayingController.PlaybackState(
            isPlaying: true,
            title: "Completely Different",
            bundleIdentifier: "com.apple.Safari"
        )
        XCTAssertTrue(
            YouTubePlaybackDetector.matchesNowPlaying(
                safariPlaying,
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: "My Video"
            )
        )
        XCTAssertFalse(
            YouTubePlaybackDetector.matchesNowPlaying(
                safariPlaying,
                browserBundleIdentifier: "com.google.Chrome",
                pageTitle: "My Video"
            )
        )

        let unidentified = NowPlayingController.PlaybackState(
            isPlaying: true,
            title: "My Video - YouTube"
        )
        XCTAssertTrue(
            YouTubePlaybackDetector.matchesNowPlaying(
                unidentified,
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: "My Video"
            )
        )
        XCTAssertTrue(
            YouTubePlaybackDetector.matchesNowPlaying(
                NowPlayingController.PlaybackState(isPlaying: true, title: "My Video"),
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: "My Video - YouTube"
            )
        )
        XCTAssertFalse(
            YouTubePlaybackDetector.matchesNowPlaying(
                NowPlayingController.PlaybackState(isPlaying: true, title: "Other Video"),
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: "My Video"
            )
        )

        let paused = NowPlayingController.PlaybackState(
            isPlaying: false,
            title: "My Video",
            bundleIdentifier: "com.apple.Safari"
        )
        XCTAssertFalse(
            YouTubePlaybackDetector.matchesNowPlaying(
                paused,
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: "My Video"
            )
        )

        XCTAssertFalse(
            YouTubePlaybackDetector.matchesNowPlaying(
                NowPlayingController.PlaybackState(isPlaying: true),
                browserBundleIdentifier: "com.apple.Safari",
                pageTitle: nil
            )
        )
    }
}
