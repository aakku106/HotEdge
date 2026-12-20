import AppKit
import Foundation

/// Production `YouTubePlaybackDetecting` implementation. It is entirely local:
/// it asks running supported browsers for their active tab through AppleScript
/// (and a tiny DOM playback check when the browser allows JavaScript from Apple
/// Events), falling back to the local Now Playing session when JavaScript
/// automation is disabled.
final class YouTubePlaybackDetector: YouTubePlaybackDetecting {
    static let shared = YouTubePlaybackDetector()

    enum ScriptKind: Equatable {
        case safari
        case chromium
    }

    struct Browser: Equatable {
        let bundleIdentifier: String
        let applicationName: String
        let kind: ScriptKind
    }

    static let supportedBrowsers: [Browser] = [
        Browser(bundleIdentifier: "com.apple.Safari", applicationName: "Safari", kind: .safari),
        Browser(bundleIdentifier: "com.google.Chrome", applicationName: "Google Chrome", kind: .chromium),
        Browser(bundleIdentifier: "company.thebrowser.Browser", applicationName: "Arc", kind: .chromium),
        Browser(bundleIdentifier: "com.brave.Browser", applicationName: "Brave Browser", kind: .chromium),
        Browser(bundleIdentifier: "com.microsoft.edgemac", applicationName: "Microsoft Edge", kind: .chromium),
        Browser(bundleIdentifier: "com.vivaldi.Vivaldi", applicationName: "Vivaldi", kind: .chromium),
        Browser(bundleIdentifier: "com.operasoftware.Opera", applicationName: "Opera", kind: .chromium),
        Browser(bundleIdentifier: "org.chromium.Chromium", applicationName: "Chromium", kind: .chromium)
    ]

    static var supportedBrowserNames: [String] {
        supportedBrowsers.map(\.applicationName)
    }

    struct PageInfo: Equatable {
        let browser: Browser
        let url: String
        let title: String
    }

    struct DetectionOutcome: Equatable {
        let status: YouTubePlaybackStatus?
        let foregroundYouTubeURL: String?

        var foregroundHadYouTube: Bool { foregroundYouTubeURL != nil }
    }

    struct PollPlan: Equatable {
        let foregroundDue: Bool
        let backgroundDue: Bool
    }

    private let nowPlaying: NowPlayingController
    private let queue = DispatchQueue(label: "io.github.aakku106.hotedge.youtube")
    private let backgroundCheckInterval: TimeInterval
    private let foregroundIdleInterval: TimeInterval
    private let foregroundPlayingInterval: TimeInterval
    private let clock: () -> Date
    /// Accessed on the main thread only; prevents overlapping AppleScript
    /// checks if a browser is slow or waiting on an Automation prompt.
    private var isFetching = false
    /// Last playing status reported to `MusicBehaviorController`. Used to
    /// keep stop detection fast while avoiding background work when idle.
    private var lastStatus: YouTubePlaybackStatus?
    private var lastForegroundYouTubeURL: String?
    private var lastBackgroundCheck = Date.distantPast
    private var lastForegroundCheck = Date.distantPast
    private var fetchGeneration: UInt64 = 0

    /// - Parameters:
    ///   - backgroundCheckInterval: How often to check background tabs and Now
    ///     Playing when no supported browser is frontmost. This is the expensive
    ///     AppleScript/JXA path, so it runs much less often than the timer tick.
    ///   - foregroundIdleInterval: How often to re-check the frontmost browser's
    ///     active tab while it is not known to be playing YouTube.
    ///   - foregroundPlayingInterval: How often to re-check the frontmost
    ///     browser while it is known to be playing YouTube. Each check also
    ///     confirms background tabs so stopping resumes music promptly.
    init(
        nowPlaying: NowPlayingController = .shared,
        backgroundCheckInterval: TimeInterval = 6,
        foregroundIdleInterval: TimeInterval = 3,
        foregroundPlayingInterval: TimeInterval = 3,
        clock: @escaping () -> Date = Date.init
    ) {
        self.nowPlaying = nowPlaying
        self.backgroundCheckInterval = backgroundCheckInterval
        self.foregroundIdleInterval = foregroundIdleInterval
        self.foregroundPlayingInterval = foregroundPlayingInterval
        self.clock = clock
    }

    func reset() {
        lastStatus = nil
        lastForegroundYouTubeURL = nil
        lastBackgroundCheck = .distantPast
        lastForegroundCheck = .distantPast
        fetchGeneration &+= 1
    }

    static func pollPlan(
        now: Date,
        lastForegroundCheck: Date,
        lastBackgroundCheck: Date,
        frontmostBrowser: Browser?,
        knownPlaying: Bool,
        foregroundHadYouTube: Bool,
        foregroundIdleInterval: TimeInterval,
        foregroundPlayingInterval: TimeInterval,
        backgroundCheckInterval: TimeInterval
    ) -> PollPlan {
        // Idle pages, background tabs and non-browser apps get a much cheaper
        // cadence than a known playing YouTube page.
        let foregroundInterval = (knownPlaying && frontmostBrowser != nil && foregroundHadYouTube)
            ? foregroundPlayingInterval
            : foregroundIdleInterval
        let foregroundDue = frontmostBrowser != nil
            && now.timeIntervalSince(lastForegroundCheck) >= foregroundInterval
        let backgroundDue = now.timeIntervalSince(lastBackgroundCheck) >= backgroundCheckInterval
        return PollPlan(foregroundDue: foregroundDue, backgroundDue: backgroundDue)
    }

    func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
        startFetch(forceFullCheck: false, completion)
    }

    func fetchStatusNow(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
        startFetch(forceFullCheck: true, completion)
    }

    private func startFetch(
        forceFullCheck: Bool,
        _ completion: @escaping (YouTubePlaybackStatus?) -> Void
    ) {
        guard !isFetching else {
            if forceFullCheck {
                completion(nil)
            }
            return
        }

        let workspace = NSWorkspace.shared
        let frontmost = workspace.frontmostApplication?.bundleIdentifier
        let running = Set(workspace.runningApplications.compactMap(\.bundleIdentifier))
        let browsers = Self.supportedBrowsers
            .filter { running.contains($0.bundleIdentifier) }
            .sorted { lhs, rhs in
                (lhs.bundleIdentifier == frontmost ? 0 : 1) < (rhs.bundleIdentifier == frontmost ? 0 : 1)
            }
        guard !browsers.isEmpty else {
            lastForegroundYouTubeURL = nil
            if forceFullCheck || lastStatus != nil {
                lastStatus = nil
                completion(nil)
            }
            return
        }

        let frontmostBrowser = browsers.first { $0.bundleIdentifier == frontmost }
        let now = clock()
        let knownPlaying = lastStatus?.isPlaying == true
        let plan: PollPlan
        if forceFullCheck {
            plan = PollPlan(
                foregroundDue: frontmostBrowser != nil,
                backgroundDue: true
            )
        } else {
            plan = Self.pollPlan(
                now: now,
                lastForegroundCheck: lastForegroundCheck,
                lastBackgroundCheck: lastBackgroundCheck,
                frontmostBrowser: frontmostBrowser,
                knownPlaying: knownPlaying,
                foregroundHadYouTube: lastForegroundYouTubeURL != nil,
                foregroundIdleInterval: foregroundIdleInterval,
                foregroundPlayingInterval: foregroundPlayingInterval,
                backgroundCheckInterval: backgroundCheckInterval
            )
            guard plan.foregroundDue || plan.backgroundDue else { return }
        }
        // While a foreground YouTube page is known to be playing, re-checking
        // it also confirms background tabs and Now Playing in the same pass so
        // stopping can resume music without an extra delayed poll.
        let confirmBackground = plan.foregroundDue
            && knownPlaying
            && frontmostBrowser != nil
            && lastForegroundYouTubeURL != nil
        let runBackground = plan.backgroundDue || confirmBackground
        if plan.foregroundDue { lastForegroundCheck = now }
        if runBackground { lastBackgroundCheck = now }

        isFetching = true
        let generation = fetchGeneration
        queue.async { [weak self] in
            let outcome = Self.detect(
                browsers: browsers,
                frontmostBrowser: frontmostBrowser,
                foregroundCheck: plan.foregroundDue,
                backgroundCheck: runBackground,
                pageInfo: Self.pageInfo(for:),
                playbackState: Self.playbackState(for:),
                openTabs: Self.openTabs(for:),
                nowPlayingState: { [weak self] in self?.nowPlaying.fetchStateSync() }
            )
            DispatchQueue.main.async {
                guard let self else {
                    completion(outcome.status)
                    return
                }
                self.isFetching = false
                guard generation == self.fetchGeneration else { return }

                self.lastForegroundYouTubeURL = outcome.foregroundYouTubeURL

                if let status = outcome.status {
                    self.lastStatus = status
                    completion(status)
                    return
                }

                if let lastStatus = self.lastStatus, lastStatus.isPlaying {
                    // A foreground-only check cannot rule out a background
                    // YouTube tab, so keep the known state until a full
                    // background check confirms it.
                    if runBackground {
                        self.lastStatus = nil
                        completion(nil)
                    }
                    return
                }

                self.lastStatus = nil
                completion(nil)
            }
        }
    }

    static func detect(
        browsers: [Browser],
        frontmostBrowser: Browser?,
        foregroundCheck: Bool,
        backgroundCheck: Bool,
        pageInfo: (Browser) -> PageInfo?,
        playbackState: (PageInfo) -> Bool?,
        openTabs: (Browser) -> [PageInfo],
        nowPlayingState: () -> NowPlayingController.PlaybackState?
    ) -> DetectionOutcome {
        var fallbackCandidates: [PageInfo] = []
        var inspected = Set<String>()
        var foregroundYouTubeURL: String?

        func makeOutcome(_ status: YouTubePlaybackStatus?) -> DetectionOutcome {
            DetectionOutcome(status: status, foregroundYouTubeURL: foregroundYouTubeURL)
        }

        if foregroundCheck, let frontmostBrowser {
            inspected.insert(frontmostBrowser.bundleIdentifier)
            if let page = pageInfo(frontmostBrowser),
               isYouTubeWatchURL(page.url) {
                foregroundYouTubeURL = page.url
                if let playing = playbackState(page) {
                    if playing {
                        return makeOutcome(status(for: page, playing: true))
                    }
                } else {
                    // JavaScript from Apple Events is disabled or unsupported
                    // for this browser; Now Playing may still identify it.
                    fallbackCandidates.append(page)
                }
            }
        }

        if backgroundCheck {
            for browser in browsers where !inspected.contains(browser.bundleIdentifier) {
                if let page = pageInfo(browser),
                   isYouTubeWatchURL(page.url) {
                    if let playing = playbackState(page) {
                        if playing {
                            return makeOutcome(status(for: page, playing: true))
                        }
                    } else {
                        fallbackCandidates.append(page)
                    }
                }
            }
        }

        // Do not spawn the JXA Now Playing probe unless there is a YouTube
        // fallback candidate or this is a periodic background-tab check. On an
        // ordinary foreground non-YouTube page this leaves only one AppleScript
        // check, and only every `foregroundIdleInterval` seconds.
        guard backgroundCheck || !fallbackCandidates.isEmpty else {
            return makeOutcome(nil)
        }
        guard let state = nowPlayingState(), state.isPlaying else {
            return makeOutcome(nil)
        }

        for candidate in fallbackCandidates
        where matchesNowPlaying(state, candidate: candidate) {
            return makeOutcome(status(for: candidate, playing: true))
        }

        guard backgroundCheck else {
            return makeOutcome(nil)
        }

        // Background-tab fallback: when JS automation is disabled (Safari's
        // default) or YouTube plays in a non-active tab, Now Playing tells us
        // the playing browser/title and we match it against open tab URLs.
        let matchingBrowsers: [Browser]
        if let bundle = state.bundleIdentifier {
            matchingBrowsers = browsers.filter { $0.bundleIdentifier == bundle }
        } else {
            matchingBrowsers = browsers
        }
        for browser in matchingBrowsers {
            for page in openTabs(browser)
            where isYouTubeWatchURL(page.url) && matchesNowPlaying(state, candidate: page) {
                // If Now Playing only tells us the browser bundle (no title),
                // only treat it as YouTube when the title also matches so
                // non-YouTube audio in another tab is not misclassified.
                if let stateTitle = normalizedTitle(state.title),
                   let pageTitle = normalizedTitle(page.title),
                   titlesMatch(stateTitle, pageTitle) {
                    return makeOutcome(status(for: page, playing: true))
                }
            }
        }
        return makeOutcome(nil)
    }

    private static func status(for page: PageInfo, playing: Bool) -> YouTubePlaybackStatus {
        YouTubePlaybackStatus(
            isPlaying: playing,
            browserBundleIdentifier: page.browser.bundleIdentifier,
            url: page.url,
            title: page.title
        )
    }

    // MARK: - Pure helpers (tested)

    static func isYouTubeWatchURL(_ string: String) -> Bool {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host?.lowercased() else { return false }
        let path = url.path.lowercased()

        if host == "youtu.be" || host == "www.youtu.be" {
            return path.split(separator: "/").count >= 1
        }
        guard host == "youtube.com" || host.hasSuffix(".youtube.com") else { return false }
        guard host != "music.youtube.com" else { return false }
        return path == "/watch"
            || path.hasPrefix("/watch/")
            || path.hasPrefix("/shorts/")
            || path.hasPrefix("/live/")
            || path.hasPrefix("/embed/")
    }

    static func matchesNowPlaying(
        _ state: NowPlayingController.PlaybackState,
        browserBundleIdentifier: String,
        pageTitle: String?
    ) -> Bool {
        guard state.isPlaying else { return false }
        if let bundle = state.bundleIdentifier {
            return bundle == browserBundleIdentifier
        }
        guard let stateTitle = normalizedTitle(state.title),
              let pageTitle = normalizedTitle(pageTitle) else { return false }
        return titlesMatch(stateTitle, pageTitle)
    }

    private static func titlesMatch(_ lhs: String, _ rhs: String) -> Bool {
        lhs == rhs || lhs.contains(rhs) || rhs.contains(lhs)
    }

    private static func matchesNowPlaying(_ state: NowPlayingController.PlaybackState, candidate: PageInfo) -> Bool {
        matchesNowPlaying(
            state,
            browserBundleIdentifier: candidate.browser.bundleIdentifier,
            pageTitle: candidate.title
        )
    }

    private static func normalizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        var normalized = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        for suffix in [" - youtube", " – youtube", " | youtube"] {
            if normalized.hasSuffix(suffix) {
                normalized = String(normalized.dropLast(suffix.count))
            }
        }
        normalized = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }

    static func parsePageInfo(_ output: String?) -> (url: String, title: String)? {
        guard let output else { return nil }
        let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "none" else { return nil }
        let lines = trimmed.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let url = lines.first.map(String.init)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !url.isEmpty else { return nil }
        let title = lines.count > 1
            ? String(lines[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        return (url, title)
    }

    static func parsePlaybackResult(_ output: String?) -> Bool? {
        guard let output else { return nil }
        switch output.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "1", "yes": return true
        case "false", "0", "no": return false
        default: return nil
        }
    }

    static func parseTabList(_ output: String?) -> [(url: String, title: String)] {
        guard let output else { return [] }
        return output
            .components(separatedBy: "\u{1E}")
            .compactMap { entry in
                let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty, trimmed.lowercased() != "none" else { return nil }
                let parts = trimmed.components(separatedBy: "\u{1F}")
                let url = parts.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !url.isEmpty else { return nil }
                let title = parts.count > 1
                    ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                    : ""
                return (url, title)
            }
    }

    static func pageInfoScript(for browser: Browser) -> String {
        let target: String
        switch browser.kind {
        case .safari:
            // Safari's tab class exposes `name` (backed by Cocoa `title`), not
            // `title`. Using `title` fails with AppleScript error -1700.
            target = """
            if (count of windows) is 0 then return "none"
              set tabURL to URL of current tab of front window
              set tabTitle to name of current tab of front window
            """
        case .chromium:
            target = """
            if (count of windows) is 0 then return "none"
              set tabURL to URL of active tab of front window
              set tabTitle to title of active tab of front window
            """
        }
        return """
        tell application id "\(browser.bundleIdentifier)"
          \(target)
          return tabURL & linefeed & tabTitle
        end tell
        """
    }

    static func openTabsScript(for browser: Browser) -> String {
        let titleProperty = browser.kind == .safari ? "name" : "title"
        return """
        tell application id "\(browser.bundleIdentifier)"
          if (count of windows) is 0 then return ""
          set out to ""
          repeat with w in windows
            repeat with t in tabs of w
              try
                set tabURL to URL of t
                set tabTitle to \(titleProperty) of t
                if tabURL is not missing value then
                  set out to out & tabURL & (ASCII character 31) & tabTitle & (ASCII character 30)
                end if
              end try
            end repeat
          end repeat
          return out
        end tell
        """
    }

    // MARK: - AppleScript

    private static func pageInfo(for browser: Browser) -> PageInfo? {
        guard let output = runAppleScript(pageInfoScript(for: browser)),
              let parsed = parsePageInfo(output) else { return nil }
        return PageInfo(browser: browser, url: parsed.url, title: parsed.title)
    }

    private static func openTabs(for browser: Browser) -> [PageInfo] {
        guard let output = runAppleScript(openTabsScript(for: browser)) else { return [] }
        return parseTabList(output).map { PageInfo(browser: browser, url: $0.url, title: $0.title) }
    }

    /// Returns true/false when the browser allows JavaScript from Apple Events,
    /// or nil when that automation is disabled/unsupported or the page has no
    /// video element to inspect.
    private static func playbackState(for page: PageInfo) -> Bool? {
        let javascript = "(() => { const videos = Array.from(document.querySelectorAll('video')); if (videos.length === 0) return 'none'; const playing = videos.some(v => !v.paused && !v.ended && v.readyState > 2); return String(playing); })()"
        let escaped = javascript
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script: String
        switch page.browser.kind {
        case .safari:
            script = """
            tell application id "\(page.browser.bundleIdentifier)"
              if (count of windows) is 0 then return "none"
              return do JavaScript "\(escaped)" in current tab of front window
            end tell
            """
        case .chromium:
            script = """
            tell application id "\(page.browser.bundleIdentifier)"
              if (count of windows) is 0 then return "none"
              tell active tab of front window
                return execute javascript "\(escaped)"
              end tell
            end tell
            """
        }
        guard let output = runAppleScript(script) else { return nil }
        return parsePlaybackResult(output)
    }

    private static func runAppleScript(_ source: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", source]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        return String(decoding: data, as: UTF8.self)
    }
}
