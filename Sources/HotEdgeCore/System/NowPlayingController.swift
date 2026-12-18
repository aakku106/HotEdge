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

    /// JavaScript for Automation. Prints "elapsed duration" in seconds, or "none".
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
        const v = info.valueForKey(key);
        return (v && !v.isNil()) ? ObjC.unwrap(v) : null;
      };
      const duration = value('kMRMediaRemoteNowPlayingInfoDuration');
      if (!duration) return 'none';
      let elapsed = value('kMRMediaRemoteNowPlayingInfoElapsedTime') || 0;
      const rate = value('kMRMediaRemoteNowPlayingInfoPlaybackRate') || 0;
      // The elapsed time is from when the info was last updated, so add
      // the time that has passed since then.
      const stamp = info.valueForKey('kMRMediaRemoteNowPlayingInfoTimestamp');
      if (stamp && !stamp.isNil()) elapsed += -stamp.timeIntervalSinceNow * rate;
      return elapsed + ' ' + duration;
    }
    """

    /// Finds out where the current media is. Calls back on the main thread,
    /// with nil when nothing is playing.
    public func fetchPosition(_ completion: @escaping (Position?) -> Void) {
        queue.async {
            let position = Self.runScript()
            DispatchQueue.main.async { completion(position) }
        }
    }

    /// Jumps the current media to `seconds`.
    public func seek(to seconds: Double) {
        setElapsedTime?(max(0, seconds))
    }

    private static func runScript() -> Position? {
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

        let data = output.fileHandleForReading.readDataToEndOfFile()
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = text.split(separator: " ")
        guard parts.count == 2,
              let elapsed = Double(parts[0]),
              let duration = Double(parts[1]),
              duration > 0 else {
            return nil
        }
        return Position(elapsed: elapsed, duration: duration)
    }
}

extension NowPlayingController: NowPlayingControlling {}
