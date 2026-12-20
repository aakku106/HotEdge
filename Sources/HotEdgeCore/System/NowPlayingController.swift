import Foundation

/// Now Playing surface used by `AppCoordinator`; tests inject a stub.
protocol NowPlayingControlling: AnyObject {
    func fetchPosition(_ completion: @escaping (NowPlayingController.Position?) -> Void)
    func seek(to seconds: Double)
}

/// Reads and changes the position of whatever is playing right now
/// (YouTube in a browser, Spotify, Music, ...).
///
/// Since macOS 15.4 normal apps are not allowed to *read* Now Playing info,
/// so reading goes through Apple's own `osascript`, which still is.
/// Changing the position still works directly through MediaRemote.
public final class NowPlayingController {
    public static let shared = NowPlayingController()

    public struct Position: Equatable {
        public var elapsed: Double
        public var duration: Double
    }

    /// Richer Now Playing snapshot used by Music Behavior to tell whether
    /// background music is playing, paused, or owned by a triggering app.
    public struct PlaybackState: Equatable, Sendable {
        public var isPlaying: Bool
        public var elapsed: Double
        public var duration: Double
        public var title: String?
        public var artist: String?
        public var bundleIdentifier: String?

        public init(
            isPlaying: Bool,
            elapsed: Double = 0,
            duration: Double = 0,
            title: String? = nil,
            artist: String? = nil,
            bundleIdentifier: String? = nil
        ) {
            self.isPlaying = isPlaying
            self.elapsed = elapsed
            self.duration = duration
            self.title = title
            self.artist = artist
            self.bundleIdentifier = bundleIdentifier
        }
    }

    private typealias SetElapsedTimeFunction = @convention(c) (Double) -> Void
    private let setElapsedTime: SetElapsedTimeFunction?
    private let queue = DispatchQueue(label: "io.github.aakku106.hotedge.nowplaying")

    private init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if let handle = dlopen(path, RTLD_NOW),
           let symbol = dlsym(handle, "MRMediaRemoteSetElapsedTime") {
            setElapsedTime = unsafeBitCast(symbol, to: SetElapsedTimeFunction.self)
        } else {
            setElapsedTime = nil
        }
    }

    /// JavaScript for Automation. Prints a JSON snapshot, or "none".
    private static let script = """
    ObjC.import('Foundation');
    function run() {
      $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
      const request = $.NSClassFromString('MRNowPlayingRequest');
      if (!request || request.isNil()) return 'none';
      const item = request.localNowPlayingItem;
      if (!item || item.isNil()) return 'none';
      const info = item.nowPlayingInfo;
      if (!info || info.isNil()) return 'none';
      const value = (key) => {
        try {
          const v = info.valueForKey(key);
          return (v && !v.isNil()) ? ObjC.unwrap(v) : null;
        } catch (e) {
          return null;
        }
      };
      const stringValue = (candidate) => {
        try {
          if (typeof candidate === 'string') return candidate.length > 0 ? candidate : null;
          const v = (candidate && !candidate.isNil()) ? ObjC.unwrap(candidate) : null;
          return (typeof v === 'string' && v.length > 0) ? v : null;
        } catch (e) {
          return null;
        }
      };
      const duration = value('kMRMediaRemoteNowPlayingInfoDuration') || 0;
      let elapsed = value('kMRMediaRemoteNowPlayingInfoElapsedTime') || 0;
      const rate = value('kMRMediaRemoteNowPlayingInfoPlaybackRate') || 0;
      // The elapsed time is from when the info was last updated, so add
      // the time that has passed since then.
      try {
        const stamp = info.valueForKey('kMRMediaRemoteNowPlayingInfoTimestamp');
        if (stamp && !stamp.isNil()) elapsed += -stamp.timeIntervalSinceNow * rate;
      } catch (e) {}
      let bundle = null;
      try {
        bundle = stringValue(item.valueForKey('bundleIdentifier'));
      } catch (e) {}
      if (!bundle) {
        try {
          const path = request.localNowPlayingPlayerPath;
          if (path && !path.isNil()) {
            const client = path.valueForKey('client');
            if (client && !client.isNil()) {
              bundle = stringValue(client.valueForKey('bundleIdentifier'));
              if (bundle && bundle.indexOf('com.apple.WebKit') === 0) {
                const parentBundle = stringValue(client.valueForKey('parentApplicationBundleIdentifier'));
                if (parentBundle) bundle = parentBundle;
              }
            }
          }
        } catch (e) {}
      }
      return JSON.stringify({
        isPlaying: rate > 0,
        elapsed: elapsed,
        duration: duration,
        title: stringValue(value('kMRMediaRemoteNowPlayingInfoTitle')),
        artist: stringValue(value('kMRMediaRemoteNowPlayingInfoArtist')),
        bundleIdentifier: bundle
      });
    }
    """

    /// Finds out where the current media is. Calls back on the main thread,
    /// with nil when nothing is playing.
    public func fetchPosition(_ completion: @escaping (Position?) -> Void) {
        queue.async {
            let position = Self.runScript().flatMap { state -> Position? in
                guard state.duration > 0 else { return nil }
                return Position(elapsed: state.elapsed, duration: state.duration)
            }
            DispatchQueue.main.async { completion(position) }
        }
    }

    /// Reads the current playback state, including whether it is playing and
    /// which app owns it. Calls back on the main thread with nil when no media
    /// session is available.
    public func fetchState(_ completion: @escaping (PlaybackState?) -> Void) {
        queue.async {
            let state = Self.runScript()
            DispatchQueue.main.async { completion(state) }
        }
    }

    /// Synchronous variant used by background detectors that already run off
    /// the main thread.
    func fetchStateSync() -> PlaybackState? {
        Self.runScript()
    }

    /// Jumps the current media to `seconds`.
    public func seek(to seconds: Double) {
        setElapsedTime?(max(0, seconds))
    }

    private static func runScript() -> PlaybackState? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-l", "JavaScript", "-e", script]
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
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return parseState(text)
    }

    /// Parses the output of `script`; exposed internally for tests.
    static func parseState(_ text: String) -> PlaybackState? {
        guard text != "none", let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let dictionary = object as? [String: Any] else {
            return nil
        }
        let elapsed = (dictionary["elapsed"] as? NSNumber)?.doubleValue ?? 0
        let duration = (dictionary["duration"] as? NSNumber)?.doubleValue ?? 0
        let isPlaying = (dictionary["isPlaying"] as? NSNumber)?.boolValue ?? false
        func nonEmptyString(_ key: String) -> String? {
            guard let value = dictionary[key] as? String else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return PlaybackState(
            isPlaying: isPlaying,
            elapsed: elapsed,
            duration: duration,
            title: nonEmptyString("title"),
            artist: nonEmptyString("artist"),
            bundleIdentifier: nonEmptyString("bundleIdentifier")
        )
    }
}

extension NowPlayingController: NowPlayingControlling {}
