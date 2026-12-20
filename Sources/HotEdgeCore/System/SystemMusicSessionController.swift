import AppKit
import Foundation
import ObjectiveC

/// Production `MusicSessionControlling` backed by the system Now Playing
/// reader, scriptable media apps and MediaRemote's per-player commands.
///
/// macOS only exposes one "Now Playing" session, and a browser playing YouTube
/// often takes that slot away from the background music app. `fetchSessions`
/// therefore combines the system session with playback state read from the
/// candidate music apps themselves. Commands are sent to the exact app that
/// was paused so a YouTube page is never paused by mistake.
final class SystemMusicSessionController: MusicSessionControlling {
    static let shared = SystemMusicSessionController()

    private enum MediaRemoteCommand: UInt32 {
        case play = 0
        case pause = 1
        case togglePlayPause = 2
    }

    private static let scriptableMediaBundleIdentifiers: Set<String> = [
        MusicBehaviorApp.music.bundleIdentifier,
        MusicBehaviorApp.spotify.bundleIdentifier
    ]

    private let nowPlaying: NowPlayingController
    private let sender: MediaRemoteSender
    private let mediaKeys: MediaKeyController
    private let workQueue = DispatchQueue(label: "io.github.aakku106.hotedge.musicsession")

    init(
        nowPlaying: NowPlayingController = .shared,
        sender: MediaRemoteSender = .shared,
        mediaKeys: MediaKeyController = .shared
    ) {
        self.nowPlaying = nowPlaying
        self.sender = sender
        self.mediaKeys = mediaKeys
    }

    // MARK: - Reading

    func fetchSessions(
        candidateBundleIdentifiers: [String],
        completion: @escaping ([MusicSession]) -> Void
    ) {
        nowPlaying.fetchState { [weak self] state in
            let local = state.map(Self.session(from:))
            guard let self else {
                completion(local.map { [$0] } ?? [])
                return
            }

            let running = Self.runningBundleIdentifiers()
            var seen = Set<String>()
            let candidates = candidateBundleIdentifiers.filter { bundle in
                !bundle.isEmpty
                    && bundle != state?.bundleIdentifier
                    && running.contains(bundle)
                    && seen.insert(bundle).inserted
            }
            guard !candidates.isEmpty else {
                completion(local.map { [$0] } ?? [])
                return
            }

            self.workQueue.async {
                let queried = candidates.compactMap(Self.queryPlaybackState)
                DispatchQueue.main.async {
                    var sessions: [MusicSession] = []
                    if let local { sessions.append(local) }
                    sessions.append(contentsOf: queried)
                    completion(sessions)
                }
            }
        }
    }

    static func session(from state: NowPlayingController.PlaybackState) -> MusicSession {
        MusicSession(
            isPlaying: state.isPlaying,
            bundleIdentifier: state.bundleIdentifier,
            title: state.title,
            artist: state.artist
        )
    }

    private static func runningBundleIdentifiers() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    private static func queryPlaybackState(bundleIdentifier: String) -> MusicSession? {
        guard !bundleIdentifier.isEmpty else { return nil }
        let script = playbackQueryScript(bundleIdentifier: bundleIdentifier)
        guard let output = runAppleScript(script) else { return nil }
        return parsePlaybackState(output, bundleIdentifier: bundleIdentifier)
    }

    /// Parses the `playing|paused|stopped`, title and artist lines printed by
    /// `playbackQueryScript`; exposed internally for tests.
    static func parsePlaybackState(_ output: String, bundleIdentifier: String) -> MusicSession? {
        let lines = output.components(separatedBy: "\n")
        guard let first = lines.first else { return nil }
        let state = first.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard state == "playing" || state == "paused" || state == "stopped" else { return nil }
        let title = lines.count > 1 ? nonEmpty(lines[1]) : nil
        let artist = lines.count > 2 ? nonEmpty(lines[2]) : nil
        return MusicSession(
            isPlaying: state == "playing",
            bundleIdentifier: bundleIdentifier,
            title: title,
            artist: artist
        )
    }

    private static func nonEmpty(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Control

    func pause(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
        send(.pause, to: session, completion: completion)
    }

    func resume(_ session: MusicSession, completion: @escaping (Bool) -> Void) {
        send(.play, to: session, completion: completion)
    }

    func togglePlayPause(for bundleIdentifier: String, completion: @escaping (Bool) -> Void) {
        guard !bundleIdentifier.isEmpty,
              NSWorkspace.shared.runningApplications.contains(where: {
                  $0.bundleIdentifier == bundleIdentifier
              }) else {
            completion(false)
            return
        }

        workQueue.async { [weak self] in
            guard let self else { return }
            if Self.scriptableMediaBundleIdentifiers.contains(bundleIdentifier) {
                let script = Self.controlScript(
                    bundleIdentifier: bundleIdentifier,
                    command: "playpause"
                )
                if Self.runAppleScript(script) != nil {
                    DispatchQueue.main.async { completion(true) }
                    return
                }
            }

            if self.sender.send(
                command: MediaRemoteCommand.togglePlayPause.rawValue,
                to: bundleIdentifier,
                completion: { success in
                    DispatchQueue.main.async { completion(success) }
                }
            ) {
                return
            }

            DispatchQueue.main.async { completion(false) }
        }
    }

    private func send(
        _ command: MediaRemoteCommand,
        to session: MusicSession,
        completion: @escaping (Bool) -> Void
    ) {
        guard let bundleIdentifier = session.bundleIdentifier, !bundleIdentifier.isEmpty else {
            // Without a source app we can only address the current Now Playing
            // session. Avoid a toggle media key unless Accessibility allows it.
            let sent = sendGlobal(command)
            if !sent, AccessibilityPermission.isTrusted {
                mediaKeys.send(.playPause)
                completion(true)
            } else {
                completion(sent)
            }
            return
        }

        guard NSWorkspace.shared.runningApplications.contains(where: {
            $0.bundleIdentifier == bundleIdentifier
        }) else {
            completion(false)
            return
        }

        workQueue.async { [weak self] in
            guard let self else { return }
            let script = Self.controlScript(
                bundleIdentifier: bundleIdentifier,
                command: command == .pause ? "pause" : "play"
            )
            if Self.runAppleScript(script) != nil {
                DispatchQueue.main.async { completion(true) }
                return
            }

            if self.sender.send(command: command.rawValue, to: bundleIdentifier, completion: { success in
                DispatchQueue.main.async { completion(success) }
            }) {
                return
            }

            // Last resort for the app that already owns Now Playing. Never use
            // this for a targeted source because it could toggle the browser.
            DispatchQueue.main.async { completion(false) }
        }
    }

    private func sendGlobal(_ command: MediaRemoteCommand) -> Bool {
        sender.sendGlobal(command: command.rawValue)
    }

    // MARK: - Scripts

    static func playbackQueryScript(bundleIdentifier: String) -> String {
        """
        tell application id "\(escape(bundleIdentifier))"
          if player state is playing then
            set stateText to "playing"
          else if player state is paused then
            set stateText to "paused"
          else
            set stateText to "stopped"
          end if
          set trackTitle to ""
          set trackArtist to ""
          try
            set trackTitle to name of current track
            set trackArtist to artist of current track
          end try
          return stateText & linefeed & trackTitle & linefeed & trackArtist
        end tell
        """
    }

    static func controlScript(bundleIdentifier: String, command: String) -> String {
        """
        tell application id "\(escape(bundleIdentifier))"
          \(command)
        end tell
        """
    }

    private static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    static func runAppleScript(_ source: String) -> String? {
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

/// Sends MediaRemote commands to one specific bundle identifier through the
/// private `MRNowPlayingRequest` object, with a global fallback when the
/// private classes are unavailable.
final class MediaRemoteSender {
    static let shared = MediaRemoteSender()

    private typealias MsgSendNoArgs = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
    private typealias MsgSendObject = @convention(c) (AnyObject, Selector, AnyObject) -> Unmanaged<AnyObject>?
    private typealias MsgSendObjectObjectObject = @convention(c) (AnyObject, Selector, AnyObject, AnyObject, AnyObject) -> Unmanaged<AnyObject>?
    private typealias MsgSendCommand = @convention(c) (AnyObject, Selector, UInt32, AnyObject, AnyObject, AnyObject) -> Void
    private typealias GlobalSendCommand = @convention(c) (UInt32, AnyObject?) -> UInt8

    private let globalSend: GlobalSendCommand?
    private let callbackQueue = DispatchQueue(label: "io.github.aakku106.hotedge.mediaremote")

    init() {
        let path = "/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote"
        if let handle = dlopen(path, RTLD_NOW),
           let symbol = dlsym(handle, "MRMediaRemoteSendCommand") {
            globalSend = unsafeBitCast(symbol, to: GlobalSendCommand.self)
        } else {
            globalSend = nil
        }
    }

    /// Sends a command to a specific app. Returns false when the private
    /// classes or method are missing; otherwise the completion reports whether
    /// MediaRemote delivered the command to a live client.
    func send(
        command: UInt32,
        to bundleIdentifier: String,
        completion: @escaping (Bool) -> Void
    ) -> Bool {
        guard let request = makeRequest(bundleIdentifier: bundleIdentifier) else {
            return false
        }

        let selector = NSSelectorFromString("sendCommand:options:queue:completion:")
        guard let method = class_getInstanceMethod(object_getClass(request), selector) ?? class_getInstanceMethod(type(of: request), selector) else {
            return false
        }

        let implementation = unsafeBitCast(method_getImplementation(method), to: MsgSendCommand.self)
        let block: @convention(block) (AnyObject?) -> Void = { result in
            guard let object = result as? NSObject else {
                completion(false)
                return
            }
            if object.responds(to: NSSelectorFromString("error")) {
                completion(!(object.value(forKey: "error") is NSError))
            } else {
                completion(true)
            }
        }
        let blockObject: AnyObject = unsafeBitCast(block, to: AnyObject.self)
        let options = NSDictionary()
        implementation(
            request,
            selector,
            command,
            options,
            callbackQueue,
            blockObject
        )
        return true
    }

    func sendGlobal(command: UInt32) -> Bool {
        guard let globalSend else { return false }
        return globalSend(command, nil) != 0
    }

    private func makeRequest(bundleIdentifier: String) -> AnyObject? {
        guard let originClass = NSClassFromString("MROrigin") as? NSObject.Type,
              let playerClass = NSClassFromString("MRPlayer") as? NSObject.Type,
              let pathClass = NSClassFromString("MRPlayerPath") as? NSObject.Type,
              let requestClass = NSClassFromString("MRNowPlayingRequest") as? NSObject.Type,
              let origin = sendNoArgs(originClass, "localOrigin"),
              let player = sendNoArgs(playerClass, "defaultPlayer"),
              let path = makePlayerPath(
                origin: origin,
                player: player,
                bundleIdentifier: bundleIdentifier,
                pathClass: pathClass
              ),
              let request = makeRequest(with: path, requestClass: requestClass) else {
            return nil
        }
        return request
    }

    private func makePlayerPath(
        origin: AnyObject,
        player: AnyObject,
        bundleIdentifier: String,
        pathClass: NSObject.Type
    ) -> AnyObject? {
        let selector = NSSelectorFromString("initWithOrigin:bundleIdentifier:player:")
        guard let method = class_getInstanceMethod(pathClass, selector) else { return nil }
        let implementation = unsafeBitCast(method_getImplementation(method), to: MsgSendObjectObjectObject.self)
        guard let allocated = sendNoArgs(pathClass, "alloc") else { return nil }
        return implementation(allocated, selector, origin, bundleIdentifier as NSString, player)?.takeRetainedValue()
    }

    private func makeRequest(with path: AnyObject, requestClass: NSObject.Type) -> AnyObject? {
        let selector = NSSelectorFromString("initWithPlayerPath:")
        guard let method = class_getInstanceMethod(requestClass, selector) else { return nil }
        let implementation = unsafeBitCast(method_getImplementation(method), to: MsgSendObject.self)
        guard let allocated = sendNoArgs(requestClass, "alloc") else { return nil }
        return implementation(allocated, selector, path)?.takeRetainedValue()
    }

    private func sendNoArgs(_ object: AnyObject, _ name: String) -> AnyObject? {
        let selector = NSSelectorFromString(name)
        guard let method = class_getInstanceMethod(object_getClass(object), selector) ?? class_getInstanceMethod(type(of: object), selector) else {
            return nil
        }
        let implementation = unsafeBitCast(method_getImplementation(method), to: MsgSendNoArgs.self)
        return implementation(object, selector)?.takeUnretainedValue()
    }
}
