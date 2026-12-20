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

    private struct PageInfo: Equatable {
        let browser: Browser
        let url: String
        let title: String
    }

    private let nowPlaying: NowPlayingController
    private let queue = DispatchQueue(label: "io.github.aakku106.hotedge.youtube")
    /// Accessed on the main thread only; prevents overlapping AppleScript
    /// checks if a browser is slow or waiting on an Automation prompt.
    private var isFetching = false

    init(nowPlaying: NowPlayingController = .shared) {
        self.nowPlaying = nowPlaying
    }

    func fetchStatus(_ completion: @escaping (YouTubePlaybackStatus?) -> Void) {
        guard !isFetching else { return }

        let workspace = NSWorkspace.shared
        let frontmost = workspace.frontmostApplication?.bundleIdentifier
        let running = Set(workspace.runningApplications.compactMap(\.bundleIdentifier))
        let browsers = Self.supportedBrowsers
            .filter { running.contains($0.bundleIdentifier) }
            .sorted { lhs, rhs in
                (lhs.bundleIdentifier == frontmost ? 0 : 1) < (rhs.bundleIdentifier == frontmost ? 0 : 1)
            }
        guard !browsers.isEmpty else {
            completion(nil)
            return
        }

        isFetching = true
        queue.async { [weak self] in
            let status = Self.detect(browsers: browsers) { [weak self] in
                self?.nowPlaying.fetchStateSync()
            }
            DispatchQueue.main.async {
                self?.isFetching = false
                completion(status)
            }
        }
    }

    private static func detect(
        browsers: [Browser],
        nowPlayingState: () -> NowPlayingController.PlaybackState?
    ) -> YouTubePlaybackStatus? {
        var fallbackCandidates: [PageInfo] = []

        for browser in browsers {
            if let page = pageInfo(for: browser),
               isYouTubeWatchURL(page.url) {
                if let playing = playbackState(for: page) {
                    if playing {
                        return status(for: page, playing: true)
                    }
                    // JavaScript explicitly reported no playing video in this
                    // active tab; a background tab may still be playing.
                } else {
                    // JavaScript from Apple Events is disabled or unsupported
                    // for this browser; Now Playing may still identify it.
                    fallbackCandidates.append(page)
                }
            }
        }

        guard let state = nowPlayingState(), state.isPlaying else { return nil }

        for candidate in fallbackCandidates
        where matchesNowPlaying(state, candidate: candidate) {
            return status(for: candidate, playing: true)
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
            for page in openTabs(for: browser)
            where isYouTubeWatchURL(page.url) && matchesNowPlaying(state, candidate: page) {
                // If Now Playing only tells us the browser bundle (no title),
                // only treat it as YouTube when the title also matches so
                // non-YouTube audio in another tab is not misclassified.
                if let stateTitle = normalizedTitle(state.title),
                   let pageTitle = normalizedTitle(page.title),
                   titlesMatch(stateTitle, pageTitle) {
                    return status(for: page, playing: true)
                }
            }
        }
        return nil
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
